-- Popups and helpers: lazygit, yazi, scrollback in nvim, pluck, opening a picked file, and the dev-box Rex update.
local c = require("common")

local M = {}

-- Pluck's hint labels are drawn by a twin block in a same-layout scratch tab that swaps into the pane's slot.
local function scratch_layout(node, source, hint)
  if node.block_id ~= nil then
    return rex.layout.block{ flavor = c.SHELL, options = { command = node.block_id == source and hint or { "sleep", "600" } } }
  end
  local split = node.split.direction == "horizontal" and rex.layout.horizontal or rex.layout.vertical
  return split(node.split.ratio, scratch_layout(node.split.before, source, hint), scratch_layout(node.split.after, source, hint))
end

local function block_at(node, rect)
  if node.block_id ~= nil then
    for i = 1, 4 do
      if math.abs(node.rect[i] - rect[i]) > 1e-6 then return nil end
    end
    return node.block_id
  end
  return block_at(node.split.before, rect) or block_at(node.split.after, rect)
end

-- Toggle-closing kills rex-scrollback before it can restore, so the action remembers each popup's pane.
local scrollback_sources = {}

local function toast(source, message)
  local window, bounds = c.pane_bounds(c.windows(), source)
  local size = rex.block.call(c.TERM, "size", { block_id = source })
  if bounds == nil or size == nil or size.columns == nil then return end
  local width = math.min(0.9, (#message + 8) / size.columns * bounds[3])
  local height = math.min(0.12, 1.6 / size.rows * bounds[4])
  rex.session.new_layer{
    window_id = window.window_id,
    bounds = { (1 - width) / 2, 1 - height, width, height },
    focus = false,
    layout = rex.layout.block{
      flavor = c.SHELL,
      label = message,
      options = { shell = "none", command = { "sleep", "1.2" }, size = { columns = #message + 8, rows = 1 }, exit = { on_completion = true, quick_exit_threshold_ms = 0 } },
    },
  }
end

-- The directory holding .git above the cwd, found without a process; git itself is only asked when none is found.
local function repo_root(cwd)
  local dir = cwd
  while dir ~= nil and dir ~= "" do
    local f = io.open(dir .. "/.git")
    if f ~= nil then
      f:close()
      return dir
    end
    dir = dir:match("^(.*)/[^/]+$")
  end
  local repo = rex.exec{ "git", "-C", cwd, "rev-parse", "--git-dir" }
  return repo ~= nil and repo.ok and cwd or nil
end

-- A float whose program exits on its own leaves focus on some other pane.
local function return_to_pane(source, copied)
  c.fail(select(2, rex.session.focus_block{ block_id = source }))
  if copied then toast(source, "Copied to clipboard") end
end

function M.setup()
  -- lazygit popup, 90%, on the pane's repo. Starting lazygit stalls about 0.3s whenever it has not run in the last few seconds, so the popup is hidden, not closed: popup.yml makes q hide it, and a lazygit that does quit is restarted behind it.
  rex.action{
    name = "lazygit",
    title = "Lazygit (floating)",
    category = "Tools",
    run = function(ctx, args)
      if c.forward(ctx, "lazygit") then return end
      if c.hide_kept_popup(ctx, "lazygit") then return end
      local cwd = c.block_cwd(ctx.block_id)
      local root = repo_root(cwd)
      if root == nil then
        toast(ctx.block_id, "Not a git repo")
        return
      end
      local run = 'c="${XDG_CONFIG_HOME:-$HOME/.config}/lazygit"; if [ -f "$c/config.yml" ] && [ -f "$c/popup.yml" ]; then set -- --use-config-file="$c/config.yml,$c/popup.yml"; else set --; fi; fast=0; while :; do s=$(date +%s); lazygit "$@" || break; if [ $(($(date +%s) - s)) -lt 1 ]; then fast=$((fast + 1)); else fast=0; fi; [ "$fast" -ge 2 ] && break; "${REX_BIN_DIR:+$REX_BIN_DIR/}rex" do -s "${REX_SESSION:-$REX_BLOCK}" -b "$REX_BLOCK" popup_hide >/dev/null 2>&1 || break; done'
      c.kept_popup(ctx, 0.05, 0.05, { "/bin/sh", "-c", run }, { cwd = cwd, label = "lazygit", key = root })
    end,
  }

  -- q and esc only hide the kept lazygit, so this is the way to end it.
  rex.action{
    name = "lazygit_close",
    title = "Lazygit: Close for Good",
    category = "Tools",
    run = function(ctx, args)
      if c.forward(ctx, "lazygit_close") then return end
      local root = repo_root(c.block_cwd(ctx.block_id))
      if not c.close_kept_popup(ctx, "lazygit", root) then toast(ctx.block_id, "No lazygit for this repo") end
    end,
  }

  -- Kept popups call this when their program quits, before starting it again out of sight; restore=0 leaves focus where the program moved it.
  rex.action{
    name = "popup_hide",
    title = "Hide Kept Popup",
    category = "Tools",
    args = { restore = "string?" },
    run = function(ctx, args)
      c.hide_kept_popup(ctx, nil, args.restore == "0")
    end,
  }

  -- Todo pane chat: a small popup to send firstmate context about one board item; Enter sends, the popup closes.
  rex.action{
    name = "fm_chat",
    title = "Firstmate Chat About an Item",
    category = "Tools",
    args = { title = "string", ref = "string?", qid = "string?" },
    run = function(ctx, args)
      local run = '"$HOME/.local/bin/fm-todo-chat" "$1" "$2" "$3"; "${REX_BIN_DIR:+$REX_BIN_DIR/}rex" do -s "${REX_SESSION:-$REX_BLOCK}" -b "$REX_BLOCK" popup_return source="$0" >/dev/null 2>&1'
      c.popup(ctx, 0.16, 0.18, { "/bin/sh", "-c", run, ctx.block_id, args.title, args.ref or "", args.qid or "" }, { label = "fm-chat" })
    end,
  }

  -- Firstmate's Todo board beside its pane, at fm-todo's held width; focuses the board when it is already open.
  rex.action{
    name = "fm_todo_open",
    title = "Firstmate: Open Todo Board",
    description = "The fm-todo board in a pane right of the firstmate session's pane.",
    category = "Firstmate",
    keywords = "firstmate fm todo board rexpad tasks prs tickets pane",
    run = function(ctx, args)
      local run = [[PATH="${REX_BIN_DIR:+$REX_BIN_DIR:}$PATH"; f="${XDG_STATE_HOME:-$HOME/.local/state}/rexpad/firstmate.viewer"; before=$(cat "$f" 2>/dev/null); after=$("$HOME/.local/bin/fm-todo" show) || exit 1; if [ -n "$before" ] && [ "$before" = "$after" ]; then rex focus -s "${after%% *}" "${after#* }"; else "$HOME/.local/bin/fm-todo" refresh; fi]]
      c.fail(select(2, rex.exec.start({ "/bin/zsh", "-lc", run }, { detach = true, env = c.REX_ENV })))
    end,
  }

  -- A popup calls this when its program quits on its own; skipped once focus has left the popup.
  rex.action{
    name = "popup_return",
    title = "Return From Popup",
    category = "Tools",
    args = { source = "string" },
    run = function(ctx, args)
      local window = c.tab_of_block(c.windows(), args.source)
      if window == nil or window.focused_block_id ~= ctx.block_id then return end
      c.fail(select(2, rex.session.focus_block{ block_id = args.source }))
    end,
  }

  -- yazi in a new tab at the pane's cwd.
  rex.action{
    name = "yazi_tab",
    title = "Yazi in New Tab",
    category = "Tools",
    run = function(ctx, args)
      c.new_tab(ctx, rex.layout.block{
        flavor = c.SHELL,
        options = { command = { "yazi" }, cwd = c.block_cwd(ctx.block_id) },
      })
    end,
  }

  -- mddog beside the pane on its folder's Markdown files; zsh reads zshenv for the mise shim and MDDOG_SCALE.
  rex.action{
    name = "markdown_view",
    title = "Markdown Viewer",
    category = "Tools",
    run = function(ctx, args)
      c.fail(select(2, rex.session.new_split{
        anchor_id = ctx.block_id,
        direction = "horizontal",
        side = "after",
        focus = true,
        layout = rex.layout.block{ flavor = c.SHELL, label = "markdown", options = { command = { "/bin/zsh", "-c", "exec mdd" }, cwd = c.block_cwd(ctx.block_id) } },
      }))
    end,
  }

  -- The pane's scrollback (or its agent transcript) in nvim, over the pane.
  rex.action{
    name = "scrollback_view",
    title = "Scrollback in Nvim",
    category = "Tools",
    run = function(ctx, args)
      local closing = scrollback_sources[ctx.block_id]
      local overlay = c.pane_popup(ctx, { "/bin/sh", "-c", 'exec "$HOME/.local/bin/mux/rex/rex-scrollback" "$0"', ctx.block_id })
      if overlay ~= nil then
        scrollback_sources[overlay] = ctx.block_id
      elseif closing ~= nil then
        scrollback_sources[ctx.block_id] = nil
        return_to_pane(closing, false)
      end
    end,
  }

  -- rex-scrollback calls this on exit; skipped once focus has left the popup.
  rex.action{
    name = "scrollback_return",
    title = "Return From Scrollback",
    category = "Tools",
    args = { source = "string", copied = "boolean?" },
    run = function(ctx, args)
      scrollback_sources[ctx.block_id] = nil
      local window = c.tab_of_block(c.windows(), args.source)
      if window == nil or window.focused_block_id ~= ctx.block_id then return end
      return_to_pane(args.source, args.copied)
    end,
  }

  -- pluck: hint labels over the pane's visible tokens.
  rex.action{
    name = "pluck",
    title = "Pluck Visible Token",
    category = "Tools",
    run = function(ctx, args)
      local window = c.tab_of_block(c.windows(), ctx.block_id)
      local layout = window and c.tiled_layout(window)
      local rect = layout and c.layout_rect(layout, ctx.block_id)
      if rect == nil then return end
      local hint = { "/bin/sh", "-c", 'exec "$HOME/.local/bin/mux/rex/rex-pluck" "$0" "$1"', ctx.block_id, window.window_id }
      local created, err = rex.session.new_window{ layout = scratch_layout(layout, ctx.block_id, hint) }
      c.fail(err)
      for _, w in ipairs(c.windows().windows) do
        if w.window_id == created.window_id then
          local twin = block_at(c.tiled_layout(w), rect)
          c.fail(select(2, rex.session.swap_blocks{ block_id = ctx.block_id, other_block_id = twin }))
          c.fail(select(2, rex.session.focus_block{ block_id = twin }))
        end
      end
    end,
  }

  -- rex-pluck opens a picked file here: nvim in a new tab at its line.
  rex.action{
    name = "open_file_tab",
    title = "Open File in Nvim Tab",
    category = "Tools",
    args = { path = "string", line = "integer?" },
    run = function(ctx, args)
      c.new_tab(ctx, rex.layout.block{
        flavor = c.SHELL,
        options = { command = args.line and { "nvim", "+" .. args.line, "--", args.path } or { "nvim", "--", args.path }, cwd = args.path:match("^(.*)/") or c.HOME },
      })
    end,
  }

  -- The Lavish Library in the bridge session's kb calls this over `rex -S` for each link it opens: a new bridge tab with kb on it; zsh reads zshenv for the KB_* settings.
  rex.action{
    name = "kb_open_tab",
    title = "Open Link in a Bridge kb Tab",
    category = "Tools",
    args = { url = "string" },
    run = function(ctx, args)
      if not args.url:match("^https?://%S+$") then error("kb_open_tab: only an http(s) URL") end
      local list, err = rex.call("session.list")
      c.fail(err)
      local session
      for _, s in ipairs(list.sessions or {}) do
        if s.label == "bridge" or s.label:match("^[\128-\255]+ (.+)$") == "bridge" then session = s.session_id end
      end
      if session == nil then error("kb_open_tab: no bridge session") end
      c.fail(select(2, rex.call("session.attach", { session_id = session })))
      local view, view_err = rex.call("session.view", { session_id = session })
      c.fail(view_err)
      local showing
      for _, w in ipairs(view.windows or {}) do
        if w.window_id == view.active_window_id then
          local size = rex.block.call(c.TERM, "size", { session_id = session, block_id = w.focused_block_id })
          for _, cl in ipairs((rex.call("client.list") or {}).clients or {}) do
            if size ~= nil and cl.client_id == size.owner and cl.connection_state == "connected" then showing = cl.client_id end
          end
        end
      end
      -- Server-side focus alone leaves the app on the old tab with its keys dead, so the app showing the bridge selects the new tab itself.
      local created, err = rex.session.new_window{
        session_id = session,
        focus = showing == nil,
        layout = rex.layout.block{ flavor = c.SHELL, options = { command = { "/bin/zsh", "-c", 'KB_NO_MAIN=1 exec kb "$0"', args.url } } },
      }
      c.fail(err)
      if showing ~= nil then
        c.fail(select(2, rex.call("client.perform", {
          client_id = showing,
          action = "session.select",
          args = { session_id = session, window_id = created.window_id },
        })))
      end
    end,
  }

  -- Fills the open kb page's login from Bitwarden; the popup stays open only to show an error.
  rex.action{
    name = "kb_fill",
    title = "Fill kb Login from Bitwarden",
    category = "Tools",
    run = function(ctx, args)
      local blocks = { ctx.block_id }
      local window = c.tab_of_block(c.windows(), ctx.block_id)
      for _, layer in ipairs(window and window.layers or {}) do
        for _, b in ipairs(layer.blocks or {}) do
          if b.block_id ~= ctx.block_id then table.insert(blocks, b.block_id) end
        end
      end
      local cmd = { "/bin/bash", "-c", '"$HOME/.local/bin/kb-fill" "$@" || { printf "\\nPress any key to close"; read -rsn1 _; }; "${REX_BIN_DIR:+$REX_BIN_DIR/}rex" do -s "${REX_SESSION:-$REX_BLOCK}" -b "$REX_BLOCK" popup_return source="$1" >/dev/null 2>&1', "kb-fill" }
      for _, id in ipairs(blocks) do table.insert(cmd, id) end
      c.popup(ctx, 0.25, 0.3, cmd)
    end,
  }

  -- Moves the dev-box package to the Mac app's build, restarting its server when no agent runs.
  rex.action{
    name = "update_devbox_rex",
    title = "Update Rex on Dev Box",
    category = "Rex",
    run = function(ctx, args)
      c.popup(ctx, 0.2, 0.25, { "/bin/sh", "-c", '"$HOME/.local/bin/rex-update"; printf "\\nPress enter to close"; read _' })
    end,
  }
end

return M

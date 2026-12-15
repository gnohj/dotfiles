-- Helpers shared by the config modules: pane/tab lookups, per-host state files, and the floating popup.
local M = {}

M.TERM = "com.superlogical.terminal"
M.SHELL = M.TERM .. ".shell"
M.HOME = os.getenv("HOME")
M.STATE_DIR = M.HOME .. "/.local/state/rex-keys"

-- The server's own env has neither REX_BIN_DIR nor rex on PATH, so spawned helpers are handed the CLI dir.
local function rex_bin_dir()
  local dirs = { M.HOME .. "/.local/bin", "/usr/bin" }
  if os.getenv("REX_BIN_DIR") ~= nil then table.insert(dirs, 1, os.getenv("REX_BIN_DIR")) end
  for _, dir in ipairs(dirs) do
    local f = io.open(dir .. "/rex")
    if f ~= nil then
      f:close()
      return dir
    end
  end
end
M.REX_ENV = { REX_BIN_DIR = rex_bin_dir() }

function M.fail(err)
  if err ~= nil then error(err, 0) end
end

function M.read_state(name)
  local f = io.open(M.STATE_DIR .. "/" .. name)
  if f == nil then return nil end
  local v = f:read("*l")
  f:close()
  return v
end

function M.write_state(name, value)
  local f = io.open(M.STATE_DIR .. "/" .. name, "w")
  if f == nil then
    rex.exec({ "mkdir", "-p", M.STATE_DIR })
    f = io.open(M.STATE_DIR .. "/" .. name, "w")
  end
  if f == nil then return end
  f:write(value)
  f:close()
end

-- A key in another server's pane runs this server's action, so hand it to that server's own copy.
function M.forward(ctx, action)
  if type(ctx.server) ~= "string" then return false end
  M.fail(select(2, rex.exec.start({ "/bin/zsh", "-lc", 'exec "${REX_BIN_DIR:+$REX_BIN_DIR/}rex" --autostart=false -S "$0" do -s "$1" -b "$2" "$3"',
                                    ctx.server, ctx.session_id or "", ctx.block_id or "", action }, { detach = true, env = M.REX_ENV })))
  return true
end

function M.foreground(block_id)
  local p = rex.block.call(M.TERM, "process", { block_id = block_id })
  if p == nil then return nil end
  return p.foreground or p.child
end

function M.block_cwd(block_id)
  local fg = M.foreground(block_id)
  if fg ~= nil and fg.cwd ~= nil then return fg.cwd end
  local r = rex.block.call(M.TERM, "pwd", { block_id = block_id })
  if r ~= nil and r.pwd ~= nil then
    return (r.pwd:gsub("^file://[^/]*", ""))
  end
  return os.getenv("HOME")
end

function M.windows()
  local view, err = rex.session.view{}
  M.fail(err)
  view.windows = view.windows or {}
  return view
end

-- The app's shown tab is not the server's active_window_id, so locate the tab holding the pressed-in pane.
function M.tab_of_block(view, block_id)
  for _, w in ipairs(view.windows) do
    for _, layer in ipairs(w.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        if b.block_id == block_id then return w end
      end
    end
  end
end

function M.tiled_layout(window)
  for _, layer in ipairs(window.layers or {}) do
    if layer.kind == "tiled" then return layer.layout end
  end
end

function M.layout_rect(node, block_id)
  if node.block_id ~= nil then return node.block_id == block_id and node.rect or nil end
  if node.split == nil then return nil end
  return M.layout_rect(node.split.before, block_id) or M.layout_rect(node.split.after, block_id)
end

-- Rex window width in px and its display scale (rift), then the sidebar width in points; Mac only.
local WINDOW_PX = [[PATH=/opt/homebrew/bin:$PATH; { rift-cli query workspaces; rift-cli query displays; } 2>/dev/null | jq -rs '(.[0] | [.[].windows[]? | select(.bundle_id == "com.superlogical.rex")] | (map(select(.is_focused)) + .)[0].frame) as $w | (.[1] | map(select($w.origin.x >= .frame.origin.x and $w.origin.x < .frame.origin.x + .frame.size.width and $w.origin.y >= .frame.origin.y and $w.origin.y < .frame.origin.y + .frame.size.height))[0].backing_scale // 2) as $s | "\($w.size.width * $s)"' 2>/dev/null]]

local function measure(window, block_id)
  local layout = window and M.tiled_layout(window)
  local rect = layout and M.layout_rect(layout, block_id)
  if rect and window.zoomed_block_id == block_id then rect = { 0, 0, 1, 1 } end
  local size = rect and rex.block.call(M.TERM, "size", { block_id = block_id })
  if size == nil or size.columns == nil then return nil end
  return rect, size
end

-- A new layer is 80x24 until the app sizes it, so its program starts at the size the bounds come to: every pane spends 2 columns and 3 rows on padding and its header.
local function layer_size(rect, size, w, h)
  if rect == nil or size == nil then return nil end
  return {
    columns = math.max(1, math.floor((size.columns + 2) / rect[3] * w) - 2),
    rows = math.max(1, math.floor((size.rows + 3) / rect[4] * h) - 3),
  }
end

local WINDOW_PX_STATE = "window-px"
local REFRESH_WINDOW_PX = 'mkdir -p "$0"; v=$(' .. WINDOW_PX .. [[); case "$v" in ""|*[!0-9.]*) exit 0;; esac; printf %s "$v" > "$0/$1.$$" && mv "$0/$1.$$" "$0/$1"]]

-- Measured after the popup is up and read from state on the next open, so no process runs between the key and the layer.
local function refresh_window_px()
  rex.exec.start({ "/bin/sh", "-c", REFRESH_WINDOW_PX, M.STATE_DIR, WINDOW_PX_STATE }, { detach = true })
end

-- Sidebar width as a share of the pane area's; 0 when hidden or unknown.
local function sidebar_share(rect, size)
  if rect == nil or size == nil or size.cell_width_px == nil then return 0 end
  local window_px = tonumber(M.read_state(WINDOW_PX_STATE) or "")
  if window_px == nil then
    local r = rex.exec{ "/bin/sh", "-c", WINDOW_PX }
    window_px = tonumber(((r and r.stdout or ""):match("^(%S+)")) or "")
    if window_px ~= nil then M.write_state(WINDOW_PX_STATE, tostring(window_px)) end
  end
  if window_px == nil then return 0 end
  -- Workspace.sidebarWidth belongs to another window, so the sidebar is the width the panes leave.
  local panes_px = size.columns * size.cell_width_px / rect[3]
  if (window_px - panes_px) / panes_px < 0.05 then return 0 end
  local sidebar_px = window_px - panes_px
  return sidebar_px / (window_px - sidebar_px)
end

-- Toggle popup in one floating layer that Rex frames and closes on exit; bounds are {x,y,w,h}.
M.POPUP_LABEL = "popup"
M.POPUP_LABELS = { [M.POPUP_LABEL] = true, lazygit = true, sesh = true }
M.KEPT_LABELS = { lazygit = true }
-- lazygit keeps its last panel across a hide and has no remote control, so once hidden it is sent its own jump-to-Files key.
M.KEPT_RESET_KEY = { lazygit = "2" }

local function detach_kept(session_id, block)
  local _, err = rex.session.detach_block{ block_id = block.block_id }
  local key = M.KEPT_RESET_KEY[block.label]
  if err == nil and key ~= nil then
    rex.call("block.event", { session_id = session_id, block_id = block.block_id, event = { type = "key", payload = { key = key, text = key } } })
  end
  return err
end

function M.has_popup_label(layer)
  local b = layer.kind ~= "tiled" and layer.blocks and layer.blocks[1]
  return b and M.POPUP_LABELS[b.label] == true
end

-- Only open popups toggle closed; a pane floated with pane.float is left alone, and so is a kept popup that is hidden.
function M.is_popup(layer)
  return M.has_popup_label(layer) and layer.state ~= "minimized"
end

local function close_popups(view, window)
  local open, tab = false, window and window.window_id or view.active_window_id
  for _, w in ipairs(view.windows) do
    if w.window_id == tab then
      for _, layer in ipairs(w.layers or {}) do
        if M.is_popup(layer) then
          open = true
          if M.KEPT_LABELS[layer.blocks[1].label] then
            detach_kept(view.session_id, layer.blocks[1])
          else
            rex.session.close_layer{ layer_id = layer.layer_id }
          end
        end
      end
    end
  end
  return open
end

local function popup_key(window)
  local id = window.window_id:gsub("[^%w]", "_")
  return "popup-source-" .. id
end

-- Closing a popup leaves focus on whichever pane Rex picks, so the pane it opened from is remembered per tab.
function M.restore_popup_source(window)
  local source = window ~= nil and M.read_state(popup_key(window))
  if source then rex.session.focus_block{ block_id = source } end
end

-- Centred on the whole window, as far as the box fits beside the sidebar.
local function popup_bounds(window, block_id, side, top)
  local rect, size = measure(window, block_id)
  local left = math.max(0.01, side - sidebar_share(rect, size) / 2)
  local w, h = 1 - 2 * side, 1 - 2 * top
  return { left, top, w, h }, layer_size(rect, size, w, h)
end

function M.popup(ctx, side, top, command, opts)
  opts = opts or {}
  local view = M.windows()
  local window = M.tab_of_block(view, ctx.block_id)
  if window == nil then
    -- An empty session has no tab to float over, so the command gets a tab of its own.
    M.new_tab(ctx, rex.layout.block{ flavor = M.SHELL, label = opts.label or M.POPUP_LABEL, options = { command = command, cwd = opts.cwd, shell = opts.shell } })
    return
  end
  if close_popups(view, window) then
    M.restore_popup_source(window)
    return
  end
  M.write_state(popup_key(window), ctx.block_id)
  local bounds, size = popup_bounds(window, ctx.block_id, side, top)
  M.fail(select(2, rex.session.new_layer{
    window_id = window and window.window_id,
    bounds = bounds,
    focus = true,
    layout = rex.layout.block{ flavor = M.SHELL, label = opts.label or M.POPUP_LABEL, options = { command = command, cwd = opts.cwd, size = size, shell = opts.shell } },
  }))
  refresh_window_px()
end

local function kept_layer(window, label, block_id)
  for _, layer in ipairs(window and window.layers or {}) do
    local b = layer.kind ~= "tiled" and layer.blocks and layer.blocks[1]
    if b and ((label ~= nil and b.label == label) or (label == nil and b.block_id == block_id)) then return layer end
  end
end

-- A hidden kept popup is a detached block, held per session and key, so a tab closes with its last pane and any tab reopens the one for its key.
local function kept_key(ctx, label, key)
  return (("kept-%s-%s-%s"):format(label, ctx.session_id, key):gsub("[^%w%-]", "_"))
end

local function kept_block(name)
  local id = M.read_state(name)
  for _, b in ipairs(id and (rex.session.list_blocks{} or {}).blocks or {}) do
    if b.block_id == id then return b end
  end
end

local function still_runs(block_id, command)
  local p = rex.block.call(M.TERM, "process", { block_id = block_id })
  return p == nil or p.child == nil or p.child.argv0 == command[1]
end

local function has_other_visible_pane(window, layer)
  for _, other in ipairs(window.layers or {}) do
    if other.layer_id ~= layer.layer_id and other.state ~= "minimized" and other.blocks ~= nil and #other.blocks > 0 then return true end
  end
  return false
end

-- Hides a shown kept popup, found by label or as the layer holding the calling block; focus goes back only if the popup had it, and it is closed once the tab has no other pane, since detaching the last one would close the tab.
function M.hide_kept_popup(ctx, label)
  local window = M.tab_of_block(M.windows(), ctx.block_id)
  local layer = kept_layer(window, label, ctx.block_id)
  if layer == nil then return false end
  if not has_other_visible_pane(window, layer) then
    M.fail(select(2, rex.session.close_layer{ layer_id = layer.layer_id }))
    return true
  end
  local focused = window.focused_block_id == layer.blocks[1].block_id
  M.fail(detach_kept(ctx.session_id, layer.blocks[1]))
  if focused then M.restore_popup_source(window) end
  return true
end

-- Ends a kept popup and its program: the one shown in this tab, else the hidden one for key.
function M.close_kept_popup(ctx, label, key)
  local window = M.tab_of_block(M.windows(), ctx.block_id)
  local layer = kept_layer(window, label)
  if layer ~= nil then
    local focused = window.focused_block_id == layer.blocks[1].block_id
    M.fail(select(2, rex.session.close_layer{ layer_id = layer.layer_id }))
    if focused then M.restore_popup_source(window) end
    return true
  end
  local kept = key and kept_block(kept_key(ctx, label, key))
  if kept == nil then return false end
  M.fail(select(2, rex.call("block.close", { session_id = ctx.session_id, block_id = kept.block_id })))
  return true
end

-- A kept popup is detached instead of closed, so showing it again starts no program; opts.key names what it shows. Returns its block and whether it was reused.
function M.kept_popup(ctx, side, top, command, opts)
  local view = M.windows()
  local window = M.tab_of_block(view, ctx.block_id)
  if window == nil then return end
  if close_popups(view, window) then
    M.restore_popup_source(window)
    return
  end
  M.write_state(popup_key(window), ctx.block_id)
  local name = kept_key(ctx, opts.label, opts.key)
  local kept = kept_block(name)
  if kept ~= nil and not still_runs(kept.block_id, command) then
    rex.call("block.close", { session_id = ctx.session_id, block_id = kept.block_id })
    kept = nil
  end
  local bounds, size = popup_bounds(window, ctx.block_id, side, top)
  if kept ~= nil then
    -- A detached block can only come back through a split, so it takes 1% of the pane before floating.
    if kept.placement ~= "detached" then rex.session.detach_block{ block_id = kept.block_id } end
    M.fail(select(2, rex.session.move_block{ block_id = kept.block_id, anchor_block_id = ctx.block_id, ratio = 0.99 }))
    M.fail(select(2, rex.session.float_block{ block_id = kept.block_id, bounds = bounds }))
    M.fail(select(2, rex.session.focus_block{ block_id = kept.block_id }))
    refresh_window_px()
    return kept.block_id, true
  else
    local r, err = rex.session.new_layer{
      window_id = window.window_id,
      bounds = bounds,
      focus = true,
      layout = rex.layout.block{ flavor = M.SHELL, label = opts.label, options = { command = command, cwd = opts.cwd, size = size } },
    }
    M.fail(err)
    M.write_state(name, r.block_ids[1])
    refresh_window_px()
    return r.block_ids[1], false
  end
end

local function find_app_info(clients, client_id)
  local client
  for _, cl in ipairs(clients) do
    if cl.client_id == client_id then client = cl end
  end
  if client == nil then return nil end
  if client.info ~= nil then return client.info end
  local pid = client.principal and client.principal.pid
  for _, cl in ipairs(pid and clients or {}) do
    if cl.info ~= nil and cl.info.kind == "app" and cl.principal ~= nil and cl.principal.pid == pid then return cl.info end
  end
end

local function this_server_clients()
  local r = rex.exec({ "/bin/sh", "-c", 'exec "${REX_BIN_DIR:+$REX_BIN_DIR/}rex" --autostart=false api call client.list' }, { env = M.REX_ENV })
  local ok, decoded = pcall(rex.json.decode, r and r.stdout or "")
  return ok and type(decoded) == "table" and decoded.clients or {}
end

-- In another host's session rex.call goes to that host, which never saw the pressing client, so this server is asked through its CLI.
local function app_info(api, client_id)
  return find_app_info(this_server_clients(), client_id) or find_app_info((api.call("client.list") or {}).clients or {}, client_id) or {}
end

-- A queued select only resolves on this server, so another host's tab goes through the app's client there.
function M.select_tab(ctx, window_id)
  local args = { session_id = ctx.session_id, window_id = window_id }
  if type(ctx.server) ~= "string" then
    rex.client.queue("session.select", args)
    return
  end
  local api = rex.server(ctx.server)
  local me = app_info(api, ctx.client_id)
  for _, cl in ipairs((api.call("client.list") or {}).clients or {}) do
    local info = cl.info or {}
    if info.kind == "app" and info.label == me.label and info.name == me.name and cl.connection_state == "connected" then
      M.fail(select(2, api.call("client.perform", { client_id = cl.client_id, action = "session.select", args = args })))
      return
    end
  end
  error("No Rex app labelled " .. tostring(me.label) .. " is connected to " .. ctx.server, 0)
end

-- Rex drops a select sent before the app knows the tab; unfocused, a miss leaves the server on the shown tab.
function M.new_tab(ctx, layout)
  local created, err = rex.session.new_window{ focus = ctx.client_id == nil, layout = layout }
  M.fail(err)
  if ctx.client_id ~= nil then
    rex.exec{ "sleep", "0.05" }
    M.select_tab(ctx, created.window_id)
  end
  return created
end

function M.pane_bounds(view, block_id)
  local window = M.tab_of_block(view, block_id)
  if window == nil then return nil end
  if window.zoomed_block_id == block_id then return window, { 0, 0, 1, 1 } end
  for _, layer in ipairs(window.layers or {}) do
    local rect = layer.layout ~= nil and M.layout_rect(layer.layout, block_id)
    if rect then
      local x, y = math.max(0, rect[1]), math.max(0, rect[2])
      return window, { x, y, math.min(rect[3], 1 - x), math.min(rect[4], 1 - y) }
    end
  end
end

function M.pane_popup(ctx, command)
  local view = M.windows()
  if close_popups(view, M.tab_of_block(view, ctx.block_id)) then return nil end
  local window, bounds = M.pane_bounds(view, ctx.block_id)
  if window == nil or bounds == nil then error("Pane not found in the session layout", 0) end
  local rect, size = measure(window, ctx.block_id)
  local created, err = rex.session.new_layer{
    window_id = window.window_id,
    bounds = bounds,
    focus = true,
    layout = rex.layout.block{ flavor = M.SHELL, label = M.POPUP_LABEL, options = { command = command, size = layer_size(rect, size, bounds[3], bounds[4]) } },
  }
  M.fail(err)
  return created.block_ids[1]
end

return M

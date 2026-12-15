-- Session entries on Rex: the cmd+k sesh picker, and one palette action per entries.toml entry.
local c = require("common")
local sessions = require("sessions")

local M = {}

local function dev_windows(dir, startup)
  local options = { cwd = dir }
  if startup ~= nil then options.initial_input = startup .. "\n" end
  return { { layout = rex.layout.block{ flavor = c.SHELL, options = options } } }
end

-- Session glyphs: pinned names first, then 💻 home, 🌳 linked worktree, 🌿 repo, 📁 anything else.
local NAME_GLYPHS = { jira = "🔷", github = "🐙", diffs = "🔍", browser = "🌐", hermes = "🤖", tasks = "📝", home = c.HOME:match("^/Users/") and "🍎" or "🐧" }

local function session_glyph(name, dir)
  if NAME_GLYPHS[name] ~= nil then return NAME_GLYPHS[name] end
  if name:match("^sm%-") then return "🚢" end
  if dir == c.HOME then return "💻" end
  local d = dir
  while d ~= "" do
    local f = io.open(d .. "/.git")
    if f ~= nil then
      local line = f:read("*l")
      f:close()
      if line ~= nil and line:match("/worktrees/") then return "🌳" end
      return "🌿"
    end
    d = d:match("^(.*)/[^/]*$") or ""
  end
  return "📁"
end

local function open_session(name, dir, startup, background)
  local label = session_glyph(name, dir) .. " " .. name
  local list, err = rex.call("session.list")
  c.fail(err)
  for _, s in ipairs(list.sessions or {}) do
    if s.label == label or s.label == name or s.label:match("^[\128-\255]+ (.+)$") == name then
      if s.label ~= label then rex.call("session.set_label", { session_id = s.session_id, label = label }) end
      if not background then rex.client.queue("session.select", { session_id = s.session_id }) end
      return
    end
  end
  local s, cerr = rex.call("session.create", { label = label, initial_windows = dev_windows(dir, startup) })
  c.fail(cerr)
  rex.call("session.attach", { session_id = s.session_id })
  local view = rex.call("session.view", { session_id = s.session_id })
  if view ~= nil and view.windows[1] ~= nil then
    rex.call("session.focus_window", { session_id = s.session_id, window_id = view.windows[1].window_id })
  end
  if not background then rex.client.queue("session.select", { session_id = s.session_id }) end
end

-- entries.toml entries, the same file sesh imports.
local function read_entries(path)
  local f = io.open(path)
  if f == nil then return {} end
  local entries, cur = {}, nil
  for line in f:lines() do
    if line:match("^%s*%[%[session%]%]") then
      cur = {}
      table.insert(entries, cur)
    elseif line:match("^%s*%[") then
      cur = nil
    elseif cur ~= nil then
      local k, v = line:match('^%s*([%w_]+)%s*=%s*"(.*)"%s*$')
      if k ~= nil then cur[k] = v:gsub("\\(.)", "%1") end
    end
  end
  f:close()
  return entries
end

local function entry_action(e, dir, action)
  rex.action{
    name = action,
    title = "Session: " .. e.name .. (e.alias and ("  (" .. e.alias .. ")") or ""),
    category = "Sessions",
    keywords = (e.alias or "") .. " " .. dir,
    run = function(ctx, args)
      sessions.leave_session(ctx)
      if e.rex_host == nil and ctx.server == nil then
        open_session(e.name, dir, e.startup_command, false)
        return
      end
      -- Lua here only reaches the focused session's server, so a pinned entry or a press from another host goes through rex-session-ctl.
      c.fail(select(2, rex.exec.start({ "/bin/zsh", "-lc", 'exec "$HOME/.local/bin/mux/rex/rex-session-ctl" layout --entry "$0"', e.name },
                                      { detach = true, env = c.REX_ENV })))
    end,
  }
end

-- The picker skips the login shell (shell = "none"), so it gets the shim plus a login PATH read once per config load.
local login_path
local function sesh_path()
  if login_path == nil then
    local r = rex.exec({ "/bin/zsh", "-lc", 'printf %s "$PATH"' })
    login_path = (r ~= nil and r.ok and r.stdout ~= "") and r.stdout or "/usr/bin:/bin"
  end
  return c.HOME .. "/.local/bin/mux/rex/sesh-shim:" .. login_path
end

-- Returns each entry's alias as a key sequence ("a>b") beside its action, for the caller to bind.
function M.setup()
  -- Session at the focused pane's cwd, labelled by its basename.
  rex.action{
    name = "new_session_here",
    title = "New Session at Pane Directory",
    category = "Sessions",
    run = function(ctx, args)
      local cwd = c.block_cwd(ctx.block_id)
      sessions.leave_session(ctx)
      open_session(cwd:match("([^/]+)/?$") or "home", cwd)
    end,
  }

  -- Called by rex-session-ctl and `mux session`; an empty startup means a plain shell, background="1" builds it unselected.
  rex.action{
    name = "session_open",
    title = "Open Session Entry",
    category = "Sessions",
    args = { label = "string", dir = "string", startup = "string?", background = "string?" },
    run = function(ctx, args)
      local startup = args.startup
      if startup == "" then startup = nil end
      open_session(args.label, (args.dir:gsub("^~", c.HOME)), startup, args.background == "1")
    end,
  }

  -- sesh's picker, 22% x 50% centred; the session it opens from is recorded first so ctrl+enter returns to it.
  rex.action{
    name = "sesh_picker",
    title = "Sesh Picker",
    category = "Sessions",
    run = function(ctx)
      sessions.leave_session(ctx)
      local command = { "/usr/bin/env", "PATH=" .. sesh_path(), "SESH_NO_UPDATE_NOTIFIER=1", "SESH_REX_CLIENT=" .. (ctx.client_id or ""), "/bin/sh", "-c",
                        '"$HOME/.local/share/mise/installs/github-joshmedeski-sesh/latest/sesh" picker; exec "${REX_BIN_DIR:+$REX_BIN_DIR/}rex" do -s "${REX_SESSION:-$REX_BLOCK}" -b "$REX_BLOCK" close_pane' }
      c.popup(ctx, 0.39, 0.25, command, { label = "sesh", shell = "none" })
    end,
  }

  local entries = read_entries(c.HOME .. "/.config/rex/entries.toml")

  local aliases = {}
  for _, e in ipairs(entries) do
    if e.name ~= nil and e.path ~= nil then
      local dir = e.path:gsub("^~", c.HOME):gsub("(.)/$", "%1")
      local action = "entry_" .. e.name:lower():gsub("[^%w]", "_")
      entry_action(e, dir, action)
      if e.alias ~= nil then
        table.insert(aliases, { keys = table.concat({ e.alias:lower():match(("(.)"):rep(#e.alias)) }, ">"), action = action })
      end
    end
  end
  return aliases
end

-- Opens each autostart entry that isn't a session yet, unselected; a restart restores the rest, so this only fills in a fresh server.
function M.autostart()
  for _, e in ipairs(read_entries(c.HOME .. "/.config/rex/entries.toml")) do
    if e.autostart == "true" and e.name ~= nil and e.path ~= nil then
      open_session(e.name, (e.path:gsub("^~", c.HOME):gsub("(.)/$", "%1")), e.startup_command, true)
    end
  end
end

return M

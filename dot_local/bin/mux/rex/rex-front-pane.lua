-- Prints "<session id>\t<cwd>" for the pane the Rex app shows, for callers outside Rex (the kitty quake); showing a session re-requests its sizes, so the newest app size request marks it.
local TERM = "com.superlogical.terminal"

local function epoch(ts)
  local y, mo, d, h, mi, s, frac, tz = (ts or ""):match("^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)(%.?%d*)(.*)$")
  if y == nil then return 0 end
  y, mo = tonumber(y), tonumber(mo)
  if mo <= 2 then y = y - 1 end
  local days = 365 * y + math.floor(y / 4) - math.floor(y / 100) + math.floor(y / 400)
             + math.floor((153 * ((mo + 9) % 12) + 2) / 5) + tonumber(d)
  local offset = 0
  local sign, oh, om = tz:match("([%+%-])(%d+):(%d+)")
  if sign ~= nil then offset = (tonumber(oh) * 3600 + tonumber(om) * 60) * (sign == "-" and -1 or 1) end
  return days * 86400 + h * 3600 + mi * 60 + s + (tonumber("0" .. frac) or 0) - offset
end

local apps = {}
for _, c in ipairs((rex.call("client.list") or {}).clients or {}) do
  local info = c.info or {}
  if info.kind == "app" and info.platform == "macos" and c.connection_state == "connected" then apps[c.client_id] = true end
end

local best, best_t
for _, s in ipairs((rex.call("session.list") or {}).sessions or {}) do
  if s.label ~= "quick-terminal" then
    rex.call("session.attach", { session_id = s.session_id })
    local view = rex.call("session.view", { session_id = s.session_id })
    for _, w in ipairs((view and view.windows) or {}) do
      if w.window_id == view.active_window_id and w.focused_block_id ~= nil then
        local size = rex.block.call(TERM, "size", { session_id = s.session_id, block_id = w.focused_block_id })
        for _, d in ipairs((size and size.desired) or {}) do
          local t = epoch(d.updated_at)
          if apps[d.client_id] and (best_t == nil or t > best_t) then
            best, best_t = { session = s.session_id, block = w.focused_block_id }, t
          end
        end
      end
    end
  end
end

if best ~= nil then
  local p = rex.block.call(TERM, "process", { session_id = best.session, block_id = best.block })
  local cwd = p and ((p.foreground and p.foreground.cwd) or (p.child and p.child.cwd))
  print(best.session .. "\t" .. (cwd or ""))
end

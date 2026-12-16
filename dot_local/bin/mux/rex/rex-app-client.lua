-- Prints the client id, on host= (a `rex hosts` label, else this server), of the desktop app driving block=, matched by label since each Mac joins every server as its own client; else the only app here, else the newest there unless strict=1.
local TERM = "com.superlogical.terminal"

local function apps(api)
  local out = {}
  for _, c in ipairs((api.call("client.list") or {}).clients or {}) do
    local info = c.info or {}
    if info.kind == "app" and info.platform ~= "ios" and c.connection_state == "connected" then table.insert(out, c) end
  end
  return out
end

local here = apps(rex)

local function label_of(client_id)
  for _, c in ipairs(here) do
    if c.client_id == client_id then return c.info.label end
  end
end

-- The block's owner is the app showing it; the clients that sized it, newest first, stand in when the owner is not an app.
local function block_label(block)
  if block == "" then return nil end
  local r = rex.call("target.resolve", { kinds = { "session" }, queries = { block } })
  local t = r and r.results and r.results[1] and r.results[1].target
  if t == nil or t.session_id == nil then return nil end
  rex.call("session.attach", { session_id = t.session_id })
  local size = rex.block.call(TERM, "size", { session_id = t.session_id, block_id = block })
  if size == nil then return nil end
  local label = size.owner and label_of(size.owner)
  if label ~= nil then return label end
  local desired = size.desired or {}
  table.sort(desired, function(a, b) return (a.updated_at or "") > (b.updated_at or "") end)
  for _, d in ipairs(desired) do
    label = label_of(d.client_id)
    if label ~= nil then return label end
  end
end

local me = block_label(rex.args.block or "")
if me == nil and #here == 1 then me = here[1].info.label end

local host = rex.args.host or ""
local there = here
if host ~= "" then
  local ok, api = pcall(rex.server, host)
  if not ok or api == nil then return end
  there = apps(api)
end

local pick
for _, c in ipairs(there) do
  if me ~= nil and c.info.label == me then
    pick = c
    break
  end
end
if pick == nil and not rex.args.strict then
  for _, c in ipairs(there) do
    if pick == nil or (c.connected_at or "") > (pick.connected_at or "") then pick = c end
  end
end
if pick ~= nil then print(pick.client_id) end

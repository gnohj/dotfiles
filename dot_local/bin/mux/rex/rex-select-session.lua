-- rex-session-ctl's select in one CLI call: confirm the session is live, then have the client= desktop app (else the newest connected one) show it; prints ok, missing, no-app or the error.
local sid = "session:" .. rex.args.session

local list = rex.call("session.list")
if list ~= nil then
  local live = false
  for _, s in ipairs(list.sessions or {}) do
    if s.session_id == sid then live = true end
  end
  if not live then
    print("missing")
    return
  end
end

local app
for _, cl in ipairs((rex.call("client.list") or {}).clients or {}) do
  local info = cl.info or {}
  if info.kind == "app" and info.platform ~= "ios" and cl.connection_state == "connected" then
    if cl.client_id == rex.args.client then
      app = cl
      break
    end
    if app == nil or (cl.connected_at or "") > (app.connected_at or "") then app = cl end
  end
end
if app == nil then
  print("no-app")
  return
end

local _, err = rex.call("client.perform", { client_id = app.client_id, action = "session.select", args = { session_id = sid } })
if err == nil then
  print("ok")
elseif tostring(err):find("SessionNotFound", 1, true) then
  print("missing")
else
  print(tostring(err))
end

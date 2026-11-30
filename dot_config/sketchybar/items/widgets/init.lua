local colors = require("config.colors")
local settings = require("config.settings")
local groups = require("items.widgets.groups")

local DND_CLICK = "~/.config/sketchybar/items/widgets/dnd-click.sh"

groups.edge("status", 0, DND_CLICK)
require("items.widgets.calendar")
require("items.widgets.dnd") -- Do Not Disturb (Focus) toggle, a moon, red while Focus is off and blue while on
require("items.widgets.tailscale") -- Tailscale tailnet connection indicator
require("items.widgets.vpn") -- Cisco Secure Client on the work laptop, PIA elsewhere
require("items.widgets.wifi") -- WiFi status icon + details popover
require("items.widgets.bluetooth") -- Bluetooth power toggle + connected/paired device panel
require("items.widgets.battery")
require("items.widgets.volume")
require("items.widgets.mic")
groups.edge("status", 8, DND_CLICK)
groups.spacer()
groups.edge("system", 0)
groups.toggle("system")
require("items.widgets.uptime")
require("items.widgets.cpu_temp")
require("items.widgets.disk")
require("items.widgets.memory")
require("items.widgets.cpu")
local paint = os.getenv("HOME") .. "/.config/sketchybar/items/widgets/iheart-glyph.sh"
-- The work overlay deploys the glyph script on every Mac, so the IT-assigned account is what marks the work laptop.
local work = os.getenv("USER") ~= "gnohj" and io.open(paint, "r")
if work then
	work:close()
end
groups.glyph("system", work and "" or settings.icons.text.apple, colors.accent, 1)
if work then
	sbar.set("widgets.group_glyph.system", { icon = { background = { drawing = true, image = { scale = 0.5 } } } })
	sbar.exec(paint)
	sbar.add("event", "theme_changed")
	sbar.add("item", { drawing = false, updates = true }):subscribe("theme_changed", function()
		sbar.exec(paint)
	end)
end
groups.edge("system", 12)
groups.spacer()
groups.edge("vps", 0)
groups.toggle("vps")
groups.uptime("vps", "widgets.vps_uptime")
local vps = require("items.widgets.vps")
vps.temp()
vps.disk()
vps.memory()
vps.cpu()
groups.glyph("vps", settings.icons.text.linux, colors.accent)
if os.getenv("HOME"):match("[^/]+$") ~= "gnohj" then
	groups.start("vps", "none")
end
groups.edge("vps", 12)
groups.spacer("push")
groups.edge("push", 10)
local push = require("items.widgets.github_notification")
groups.edge("push", 10)
groups.build()
require("items.widgets.os_updates")
push()

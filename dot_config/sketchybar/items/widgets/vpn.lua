local constants = require("constants")
local settings = require("config.settings")
local colors = require("config.colors")
local dimens = require("config.dimens")

-- VPN indicator: Cisco Secure Client session time on the work laptop, PIA exit location elsewhere; left-click opens the client.
local work = os.getenv("USER") ~= "gnohj"
local vpn = sbar.add("item", constants.items.VPN, {
	position = "right",
	padding_left = 0,
	padding_right = dimens.padding.gap,
	update_freq = 30,
	icon = {
		string = settings.icons.text.vpn.on,
		font = { size = 14.0 },
		color = colors.accent,
		padding_left = 0,
		padding_right = 2,
	},
	label = {
		string = "—",
		color = colors.text,
		padding_left = 0,
		padding_right = 0,
	},
	script = work and "~/.config/sketchybar/items/widgets/vpn_cisco.sh" or "~/.config/sketchybar/items/widgets/vpn.sh",
	click_script = work and "open -a 'Cisco Secure Client'" or "open -a 'Private Internet Access'",
})

vpn:subscribe({ "forced", "routine", "system_woke", "wifi_change" })

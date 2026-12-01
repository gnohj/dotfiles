local colors = require("config.colors")
local dimens = require("config.dimens")

local dirty_repos = sbar.add("item", "widgets.dirty_repos_notification", {
	position = "left",
	padding_left = 0,
	padding_right = dimens.padding.gap,
	updates = "on",
	icon = {
		string = "󰘬",
		color = colors.accent,
		padding_left = 0,
		padding_right = 2,
	},
	label = {
		string = "􀆅",
		padding_left = 0,
		padding_right = 0,
	},
	update_freq = 60,
	script = "~/.config/sketchybar/items/widgets/dirty_repos_notification.sh",
	drawing = true,
})

dirty_repos:subscribe({ "forced", "routine", "system_woke" })

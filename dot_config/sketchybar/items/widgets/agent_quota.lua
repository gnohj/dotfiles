local colors = require("config.colors")
local dimens = require("config.dimens")

local work = io.open(os.getenv("HOME") .. "/.config/work/env", "r")
if work then
	work:close()
end

-- Tightest remaining quota window across Claude (both accounts), Codex and Copilot.
local agent_quota = sbar.add("item", "agent_quota", {
	position = "left",
	padding_left = 0,
	-- Last item in the notifications badge, so this is the badge's closing inner space.
	padding_right = 8,
	updates = "on",
	update_freq = 1800,
	icon = {
		string = work and "" or "󰚩",
		color = colors.accent,
		y_offset = 1,
		padding_left = 0,
		padding_right = 0,
		background = work and { drawing = true, image = { scale = 0.5 } } or nil,
	},
	label = {
		drawing = false,
	},
	script = "~/.config/sketchybar/items/widgets/agent-quota.sh",
})

if work then
	sbar.exec(
		"~/.config/sketchybar/items/widgets/agent-quota-icon.sh " .. string.format("0x%08x", colors.accent)
	)
end

agent_quota:subscribe({ "forced", "routine", "system_woke" })

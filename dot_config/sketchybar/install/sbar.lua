local sbarpath = "/Users/" .. os.getenv("USER") .. "/.local/share/sketchybar_lua/"
local sbar_commit = "437bd2031da38ccda75827cb7548e7baa4aa9978"
local stamp = sbarpath .. "commit"

local function installed_commit()
	local file = io.open(stamp, "r")
	if not file then
		return nil
	end
	local commit = file:read("l")
	file:close()
	return commit
end

if installed_commit() ~= sbar_commit then
	os.execute(table.concat({
		"rm -rf /tmp/SbarLua",
		"git clone https://github.com/FelixKratz/SbarLua.git /tmp/SbarLua",
		"cd /tmp/SbarLua",
		"git checkout --quiet " .. sbar_commit,
		"make install",
		"printf '%s\\n' " .. sbar_commit .. " > " .. stamp,
		"rm -rf /tmp/SbarLua",
	}, " && "))
end

package.cpath = package.cpath .. ";" .. sbarpath .. "?.so"

if not pcall(require, "cjson") then
	os.execute("luarocks install lua-cjson")
end

os.execute("(cd bridge && make)")

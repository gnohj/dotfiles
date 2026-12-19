-- load the colors once when the module is required and then expose the colors
-- directly. This avoids the need to call load_colors() in every file

local function load_colors()
  local colors = {}
  local active_file = os.getenv("HOME")
    .. "/.config/colorscheme/active/active-colorscheme.sh"

  local file = io.open(active_file, "r")
  if not file then
    error("Could not open the active colorscheme file: " .. active_file)
  end

  for line in file:lines() do
    -- Only palette hexes: a scheme also carries paths and URLs (wallpaper, video theme sources) that nvim_set_hl rejects.
    local name, value = line:match('^(gnohj_[%w_]+)=%s*"?(#%x%x%x%x%x%x)"?%s*$')
    if name then
      colors[name] = value
    end
  end

  file:close()
  return colors
end

local colors = load_colors()
colors.gnohj_selection = colors.gnohj_selection or colors.gnohj_color17

if _G.vim then
  for name, hex in pairs(colors) do
    vim.api.nvim_set_hl(0, name, { fg = hex })
  end
end

return colors

if vim.g.vscode then
  return {}
end

local colors = require("config.colors")

-- init.lua reads transparency from colorscheme-vars.sh.
local transparent = vim.g.theme_transparent == "transparent"

return {
  "folke/tokyonight.nvim",
  lazy = true,
  config = function()
    require("tokyonight").setup({
      style = "storm",
      cache = true,
      transparent = transparent,
      styles = {
        sidebars = transparent and "transparent" or "dark",
        floats = transparent and "transparent" or "dark",
      },
      on_colors = function(global_colors)
        -- Core background and foreground
        global_colors.bg = colors["gnohj_color10"]
        global_colors.bg_dark = colors["gnohj_color07"]
          or colors["gnohj_color10"]
        global_colors.bg_dark1 = colors["gnohj_color28"]
          or colors["gnohj_color07"]
          or colors["gnohj_color10"]
        global_colors.bg_highlight = transparent and global_colors.none
          or colors["gnohj_color17"]
        global_colors.bg_float = transparent and global_colors.none
          or colors["gnohj_color07"]
          or global_colors.bg_float
        global_colors.bg_popup = colors["gnohj_color07"]
          or colors["gnohj_color17"]
        global_colors.bg_search = colors["gnohj_color39"]
          or colors["gnohj_color04"]
        global_colors.bg_sidebar = transparent and global_colors.none
          or colors["gnohj_color07"]
          or global_colors.bg_sidebar
        global_colors.bg_statusline = transparent and global_colors.none
          or colors["gnohj_color10"]
        global_colors.bg_visual = colors["gnohj_color13"]
        global_colors.fg = colors["gnohj_text"] or colors["gnohj_color14"]
        global_colors.fg_dark = colors["gnohj_color09"]
        global_colors.fg_float = colors["gnohj_text"] or colors["gnohj_color14"]
        global_colors.fg_gutter = colors["gnohj_color13"]
        global_colors.fg_sidebar = colors["gnohj_color09"]
          or colors["gnohj_color13"]

        -- Only the core slots the terminal, bar and borders wear: text 03 04 05 06 09 11 14 24, with 02 green for git status and 01 for the terminal's ANSI magenta.
        local c01, c03, c04 = colors["gnohj_color01"], colors["gnohj_color03"], colors["gnohj_color04"]
        local c05, c06, c09 = colors["gnohj_color05"], colors["gnohj_color06"], colors["gnohj_color09"]
        local c11, c14 = colors["gnohj_color11"], colors["gnohj_color14"]

        global_colors.border = colors["gnohj_color13"]
        global_colors.border_highlight = c03
        global_colors.black = colors["gnohj_color10"]

        global_colors.blue = c04
        global_colors.blue0 = colors["gnohj_color39"] or c04
        global_colors.blue1 = c09
        global_colors.blue2 = c09
        global_colors.blue5 = colors["gnohj_text"] or c14
        global_colors.blue6 = c14
        global_colors.blue7 = colors["gnohj_color13"]

        global_colors.comment = c09
        global_colors.dark3 = colors["gnohj_color08"] or colors["gnohj_color13"]
        global_colors.dark5 = c09
        global_colors.terminal_black = colors["gnohj_color08"] or colors["gnohj_color13"]

        global_colors.red = c11
        global_colors.red1 = c11
        global_colors.orange = c06
        global_colors.yellow = c05
        global_colors.green = colors["gnohj_color02"]
        global_colors.green1 = colors["gnohj_text"] or c14
        global_colors.green2 = c03
        global_colors.cyan = c03
        global_colors.purple = c03
        global_colors.magenta = c03
        global_colors.magenta2 = c03
        global_colors.teal = c03

        global_colors.error = c11
        global_colors.warning = c06
        global_colors.info = c04
        global_colors.hint = c09
        global_colors.todo = c04

        global_colors.diff = {
          add = colors["gnohj_color30"] or "#334330",
          change = colors["gnohj_color28"] or "#202325",
          delete = colors["gnohj_color32"] or "#433030",
          text = colors["gnohj_color13"],
        }

        -- Same ANSI slots as the generated Ghostty and Kitty themes.
        global_colors.terminal = {
          black = colors["gnohj_color10"],
          black_bright = colors["gnohj_color08"] or colors["gnohj_color13"],
          blue = c04,
          blue_bright = c04,
          cyan = c03,
          cyan_bright = c03,
          green = colors["gnohj_color02"],
          green_bright = colors["gnohj_color02"],
          magenta = c01,
          magenta_bright = c01,
          red = c11,
          red_bright = c11,
          white = c14,
          white_bright = c14,
          yellow = c05,
          yellow_bright = c05,
        }

        global_colors.rainbow = { c04, c05, c03, c06, c11, c14, colors["gnohj_color24"] or c06 }

        global_colors.git = {
          add = colors["gnohj_color02"],
          change = c05,
          delete = c11,
          ignore = colors["gnohj_color13"],
        }
        global_colors.gitSigns = {
          change = c05,
          add = colors["gnohj_color02"],
          delete = c11,
        }

        -- Additional functional colors (keeping existing)
        global_colors.dark_cyan = colors["gnohj_color12"]
        global_colors.dark_yellow = colors["gnohj_color05"]
        global_colors.dark_green = colors["gnohj_color02"]
        global_colors.pink = colors["gnohj_color01"]
        global_colors.menu = colors["gnohj_color10"]
        global_colors.visual = colors["gnohj_color16"]
        global_colors.gutter_fg = colors["gnohj_color16"]
        global_colors.nontext = colors["gnohj_color16"]
        global_colors.white = colors["gnohj_color14"]
        global_colors.selection = colors["gnohj_color16"]
        global_colors.none = "NONE"
      end,
      on_highlights = function(hl, hl_colors)
        -- Visual mode highlight

        -- Optional RenderMarkdownCode background: gnohj_color02.

        -- Tokyo Night paints strings and parameters in hues the terminal palette has no slot for.
        hl.String = { fg = colors["gnohj_color05"] }
        hl.Character = { fg = colors["gnohj_color05"] }
        hl["@variable.parameter"] = { fg = colors["gnohj_color11"] }
        hl["@type.builtin"] = { link = "@type" }
        hl["@punctuation.bracket"] = { link = "@operator" }
        hl["@keyword.operator"] = { link = "@keyword" }
        hl["@function.builtin"] = { link = "@function" }
        hl["@constant.builtin"] = { link = "@constant" }
        hl["@constructor"] = { link = "@type" }
        hl["@variable.parameter.builtin"] = { link = "@variable.parameter" }
        hl["@lsp.type.interface"] = { link = "@type" }
        hl["@lsp.typemod.type.defaultLibrary"] = { link = "@type.builtin" }
        hl["@lsp.typemod.typeAlias.defaultLibrary"] = { link = "@type.builtin" }
        hl["@tag.delimiter.tsx"] = { fg = colors["gnohj_color09"] }
        for _, group in ipairs({ "LspKindInterface", "BlinkCmpKindInterface", "AerialInterfaceIcon", "TroubleIconInterface", "SnacksPickerIconInterface", "NoiceCompletionItemKindInterface" }) do
          hl[group] = { fg = colors["gnohj_color09"] }
        end

        hl.OkMsg = { fg = colors["gnohj_color02"] }
        hl.GrugFarResultsAddIndicator = { fg = colors["gnohj_color02"] }
        hl.GrugFarResultsRemoveIndicator = { fg = colors["gnohj_color11"] }
        hl.PackageInfoUpToDateVersion = { fg = colors["gnohj_color09"] }
        hl.PackageInfoOutdatedVersion = { fg = colors["gnohj_color11"] }
        hl.PackageInfoInErrorVersion = { fg = colors["gnohj_color11"] }
        hl.NeotestWatching = { fg = colors["gnohj_color05"] }

        hl.MiniFilesNormal = { bg = transparent and "NONE" or colors["gnohj_color10"] }
        hl.MiniFilesBorder = { fg = colors["gnohj_color04"] }
        hl.MiniFilesTitle = { fg = colors["gnohj_color04"] }
        hl.MiniFilesTitleFocused = { fg = colors["gnohj_color02"], bold = true }

        hl.MiniFilesDirectory = { fg = colors["gnohj_color04"] } -- Folder names
        hl.MiniFilesFile = { fg = colors["gnohj_color14"] } -- Regular file names

        -- Cursor and selection
        hl.MiniFilesCursorLine = { bg = colors["gnohj_selection"] } -- Current line highlight
        hl.MiniFilesCursorLineFocused = { bg = colors["gnohj_color03"], fg = colors["gnohj_color10"], bold = true }

        -- Yazi.nvim
        hl.YaziFloatBorder = { fg = colors["gnohj_color03"] }

        -- Copilot ghost text
        hl.CopilotSuggestion = { fg = colors["gnohj_color09"], italic = true }
        hl.CopilotAnnotation = { fg = colors["gnohj_color09"], italic = true }
        hl.Comment = {
          fg = colors["gnohj_color54"] or colors["gnohj_color09"],
          italic = true,
        }

        hl.DiffviewFolderSign = { fg = colors["gnohj_color03"] }
        hl.DiffviewNonText = { fg = hl_colors.comment }
        hl.diffAdded = { fg = colors["gnohj_color02"], bold = true } -- Green for added lines
        hl.diffChanged = { fg = colors["gnohj_color05"], bold = true } -- Yellow for changed
        hl.diffRemoved = { fg = colors["gnohj_color11"], bold = true } -- Red for removed
        -- Diff file headers (--- a/ and +++ b/) - ensure readable text
        hl.diffOldFile = {
          fg = colors["gnohj_color10"],
          bg = colors["gnohj_color11"],
          bold = true,
        } -- Dark on red bg
        hl.diffNewFile = {
          fg = colors["gnohj_color10"],
          bg = colors["gnohj_color02"],
          bold = true,
        } -- Dark on green bg
        hl.diffFile = { fg = colors["gnohj_color04"], bold = true } -- Blue for diff --git line
        hl.diffIndexLine = { fg = colors["gnohj_color09"] } -- Gray for index line
        hl.diffLine = { fg = colors["gnohj_color03"] } -- Cyan for @@ line numbers

        hl.DiagnosticError = { fg = colors["gnohj_color11"] }
        hl.DiagnosticWarn = { fg = colors["gnohj_color06"] } -- use orange instead of gnohj_color12
        hl.DiagnosticInfo = { fg = colors["gnohj_color04"] } -- use blue instead of cyan
        hl.DiagnosticHint = { fg = colors["gnohj_color09"] } -- use comment color
        hl.DiagnosticOk = { fg = colors["gnohj_color02"] }

        hl.GitSignsAdd = { fg = colors["gnohj_color02"] }
        hl.GitSignsChange = { fg = colors["gnohj_color05"] }
        hl.GitSignsDelete = { fg = colors["gnohj_color11"] }

        -- global diff
        hl.DiffChange =
          { fg = colors["gnohj_color27"], bg = colors["gnohj_color28"] }
        -- Diffview
        hl.DiffAdd =
          { fg = colors["gnohj_color29"], bg = colors["gnohj_color30"] }
        hl.DiffDelete =
          { fg = colors["gnohj_color31"], bg = colors["gnohj_color32"] }
        hl.DiffText = {
          fg = colors["gnohj_color33"],
          bg = colors["gnohj_color34"],
          bold = true,
        }

        -- fff.nvim picker normal text (filename, prompt body) — gnohj white.
        hl.FFFNormal = { fg = colors["gnohj_text"] or colors["gnohj_color14"] }

        -- FFF's default Comment link clashes with the selected row.
        hl.FFFDirectoryPath = { fg = colors["gnohj_color09"] }

        -- FFF git colors match gitsigns, mini.diff, and diff highlights.
        hl.FFFGitStaged = { fg = colors["gnohj_color02"] }
        hl.FFFGitModified = { fg = colors["gnohj_color05"] }
        hl.FFFGitDeleted = { fg = colors["gnohj_color11"] }
        hl.FFFGitRenamed = { fg = colors["gnohj_color04"] }
        hl.FFFGitUntracked = { fg = colors["gnohj_color02"] }
        hl.FFFGitIgnored = { fg = colors["gnohj_color09"] }
        hl.FFFGitSignStaged = { link = "FFFGitStaged" }
        hl.FFFGitSignModified = { link = "FFFGitModified" }
        hl.FFFGitSignDeleted = { link = "FFFGitDeleted" }
        hl.FFFGitSignRenamed = { link = "FFFGitRenamed" }
        hl.FFFGitSignUntracked = { link = "FFFGitUntracked" }
        hl.FFFGitSignIgnored = { link = "FFFGitIgnored" }

        -- Mini.diff overlay highlights
        hl.MiniDiffOverAdd =
          { fg = colors["gnohj_color07"], bg = colors["gnohj_color09"] }
        hl.MiniDiffOverDelete =
          { fg = colors["gnohj_color32"], bg = colors["gnohj_color33"] }
        hl.MiniDiffOverChange =
          { fg = colors["gnohj_color07"], bg = colors["gnohj_color37"] }

        -- Mini.diff sign column highlights
        hl.MiniDiffSignAdd = { fg = colors["gnohj_color02"], bg = "NONE" }
        hl.MiniDiffSignChange = { fg = colors["gnohj_color05"], bg = "NONE" }
        hl.MiniDiffSignDelete = { fg = colors["gnohj_color11"], bg = "NONE" }

        -- Dropbar git signs colors
        hl.Added = { fg = colors["gnohj_color02"] }
        hl.Changed = { fg = colors["gnohj_color05"] }
        hl.Removed = { fg = colors["gnohj_color11"] }

        -- Dropbar path colors
        hl.DropBarIconKindFolder = { fg = colors["gnohj_color09"] }
        hl.DropBarKindFolder = { fg = colors["gnohj_color04"] }
        hl.DropBarKindFile = { fg = colors["gnohj_color06"] }
        -- Optional Markdown styles: color12 quotes, blue links without undercurl.

        -- Noice default elements.
        hl.NoiceCmdlinePopupBorder = { fg = hl_colors.border }
        hl.NoiceCmdlinePopupTitle = { fg = colors["gnohj_color04"] }
        hl.NoiceCmdlineIcon = { fg = colors["gnohj_color04"] }

        -- Filter-specific elements
        hl.NoiceCmdlinePopupBorderFilter = { fg = colors["gnohj_color02"] }
        hl.NoiceCmdlineIconFilter = { fg = colors["gnohj_color02"] }
        hl.NoiceCmdlinePopupTitleFilter = { fg = colors["gnohj_color02"] }

        -- Command line elements
        hl.NoiceCmdlineIconCmdline = { fg = colors["gnohj_color04"] }
        hl.NoiceCmdlinePopupBorderCmdline = { fg = colors["gnohj_color04"] }
        hl.NoiceCmdlinePopupTitleCmdline = { fg = colors["gnohj_color04"] }

        -- Search elements
        hl.NoiceCmdlineIconSearch = { fg = colors["gnohj_color02"] }
        hl.NoiceCmdlinePopupBorderSearch = { fg = colors["gnohj_color02"] }
        hl.NoiceCmdlinePopupTitleSearch = { fg = colors["gnohj_color02"] }

        -- Lua elements
        hl.NoiceCmdlineIconLua = { fg = colors["gnohj_color05"] }
        hl.NoiceCmdlinePopupBorderLua = { fg = colors["gnohj_color05"] }
        hl.NoiceCmdlinePopupTitleLua = { fg = colors["gnohj_color05"] }

        -- Help elements
        hl.NoiceCmdlineIconHelp = { fg = colors["gnohj_color06"] }
        hl.NoiceCmdlinePopupBorderHelp = { fg = colors["gnohj_color06"] }
        hl.NoiceCmdlinePopupTitleHelp = { fg = colors["gnohj_color06"] }

        -- Input elements
        hl.NoiceCmdlineIconInput = { fg = colors["gnohj_color04"] }
        hl.NoiceCmdlinePopupBorderInput = { fg = colors["gnohj_color04"] }
        hl.NoiceCmdlinePopupTitleInput = { fg = colors["gnohj_color04"] }

        -- Calculator elements
        hl.NoiceCmdlineIconCalculator = { fg = colors["gnohj_color04"] }
        hl.NoiceCmdlinePopupBorderCalculator = { fg = colors["gnohj_color04"] }
        hl.NoiceCmdlinePopupTitleCalculator = { fg = colors["gnohj_color04"] }

        -- Completion and mini elements
        hl.NoiceCompletionItemKindDefault = { fg = colors["gnohj_color04"] }
        hl.NoiceMini = { bg = "NONE", fg = hl_colors.fg }

        -- Snacks picker input bottom border — blue to match the surrounding picker border
        hl.SnacksPickerInputBorder = { fg = colors["gnohj_color04"] }

        -- Snacks GitHub eye badge fix (reviewed timeline badge)
        hl.SnacksGhReviewCommented = {
          fg = "#ffffff",
          bg = colors["gnohj_color13"] or "#536571",
          bold = true,
        }
        -- Snacks GitHub member badge fix
        hl.SnacksGhAssocBadge = {
          fg = "#ffffff",
          bg = colors["gnohj_color13"] or "#536571",
          bold = true,
        }
      end,
    })
  end,
}

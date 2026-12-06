return {
  {
    "folke/noice.nvim",
    event = "VeryLazy",
    -- Claim the cmdline row before the dashboard lays out, or it re-centers mid-fade.
    init = function()
      if vim.fn.argc(-1) == 0 then
        vim.o.cmdheight = 0
      end
    end,
    opts = {
      cmdline = {
        view = "cmdline",
        format = {
          search_down = { view = "cmdline_popup" },
          search_up = { view = "cmdline_popup" },
        },
      },
      routes = {
        {
          filter = { event = "msg_show", kind = "bufwrite" },
          opts = { skip = true },
        },
      },
      presets = {
        -- false shows the / search as a popup, true as a bottom search bar.
        bottom_search = false,
        lsp_doc_border = true,
      },
      messages = {
        -- NOTE: If you enable messages, then the cmdline is enabled automatically.
        -- This is a current Neovim limitation.
        enabled = true, -- enables the Noice messages UI
        view = "mini", -- default view for messages
        view_error = "mini", -- view for errors
        view_warn = "mini", -- view for warnings
        view_history = "mini", -- view for :messages
        view_search = "mini", -- view for search count messages. Set to `false` to disable
      },
      notify = {
        enabled = true,
        view = "mini",
      },
      lsp = {
        message = {
          enabled = true,
          view = "mini",
        },
        progress = {
          enabled = false,
        },
      },
      views = {
        -- This sets the position for the search popup that shows up with /
        cmdline_popup = {
          position = {
            row = "40%",
            col = "50%",
          },
        },
        mini = {
          timeout = 7000, -- timeout in milliseconds
          align = "center",
          position = {
            -- Centers messages top to bottom
            row = "95%",
            -- Aligns messages to the far right
            col = "100%",
          },
        },
      },
    },
  },
}

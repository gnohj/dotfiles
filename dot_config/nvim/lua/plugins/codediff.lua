-- Codediff in its own mux window; that nvim quits via the TabClosed autocmd.
local function open_in_window(cmd, window_name, file)
  local shell_cmd
  if file then
    shell_cmd = string.format(
      [[nvim --cmd "let g:quit_after_diff=1" "%s" -c "%s"]],
      file,
      cmd
    )
  else
    shell_cmd =
      string.format([[nvim --cmd "let g:quit_after_diff=1" -c "%s"]], cmd)
  end
  require("config.mux").new_window(shell_cmd, { name = window_name })
end

return {
  "esmuellert/codediff.nvim",
  dependencies = { "MunifTanjim/nui.nvim" },
  cmd = "CodeDiff",
  keys = {
    {
      "<leader>gD",
      function()
        -- origin/HEAD is unset in bare-clone worktrees, so probe real refs instead of guessing.
        local default_branch = vim.trim(
          vim.fn.system(
            "git symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's@^refs/remotes/origin/@@'"
          )
        )
        if default_branch == "" then
          -- develop first: inferno has both origin/develop and origin/main.
          for _, candidate in ipairs({ "develop", "main", "master" }) do
            vim.fn.system({
              "git",
              "rev-parse",
              "--verify",
              "--quiet",
              "origin/" .. candidate,
            })
            if vim.v.shell_error == 0 then
              default_branch = candidate
              break
            end
          end
        end
        if default_branch == "" then
          vim.notify(
            "Could not resolve origin's default branch",
            vim.log.levels.ERROR
          )
          return
        end
        open_in_window("CodeDiff origin/" .. default_branch .. " HEAD", "🔀")
      end,
      desc = "Diff against default branch (window)",
    },
    {
      "<leader>gc",
      function()
        local file = vim.fn.expand("%:p")
        if file == "" then
          vim.notify("No file in current buffer", vim.log.levels.ERROR)
          return
        end
        open_in_window("CodeDiff file HEAD", "📄", file)
      end,
      desc = "Diff current file against HEAD (window)",
    },
    {
      "<leader>gS",
      function()
        open_in_window("CodeDiff HEAD", "📋")
      end,
      desc = "Diff all changes against HEAD (window)",
    },
  },
  config = function()
    require("codediff").setup({
      diff = {
        -- Lower timeout for faster performance with large files
        -- Skips slow char-level diffs while keeping line-level and fast char-level diffs
        -- See docs/performance.md: 500ms = "very fast, 95% quality"
        max_computation_time_ms = 500,
      },
      highlights = {
        line_insert = require("config.colors")["gnohj_color30"] or "#1a2419",
        line_delete = require("config.colors")["gnohj_color32"] or "#2a1818",
      },
      explorer = {
        width = 30, -- Sidebar width in columns (default: 40)
        view_mode = "tree", -- "list" (flat) or "tree" (directory tree)
        -- Land in the diff: j/k and <tab> only work there; <leader>e returns to the explorer.
        initial_focus = "modified", -- "explorer", "original", or "modified"
        file_filter = {
          -- Hide heavy/bundle files that are slow to diff
          ignore = {
            "*.min.js",
            "*.min.css",
            "*.bundle.js",
            "*.bundle.css",
            "**/dist/*.js",
            "**/build/*.js",
            "**/node_modules/**",
            "package-lock.json",
            "yarn.lock",
            "pnpm-lock.yaml",
            "**/index.js", -- Bundle outputs
            "**/vendor.js",
            "**/chunk-*.js",
          },
        },
      },
      keymaps = {
        view = {
          quit = "<esc>",
          next_file = "<tab>",
          prev_file = "<s-tab>",
          next_hunk = "]h",
          prev_hunk = "[h",
        },
        explorer = {
          quit = "<esc>",
        },
        history = {
          quit = "<esc>",
        },
      },
    })

    -- Patterns for files that should always have optimizations applied
    local heavy_file_patterns = {
      "index%.js$",
      "index%.mjs$",
      "bundle%.js$",
      "%.min%.js$",
      "%.min%.css$",
      "vendor%.js$",
      "chunk%-.*%.js$",
      "dist/.*%.js$",
      "build/.*%.js$",
      "%.bundle%.",
      "node_modules/",
      "package%-lock%.json$",
      "yarn%.lock$",
      "pnpm%-lock%.yaml$",
    }

    local function is_heavy_file(bufname)
      for _, pattern in ipairs(heavy_file_patterns) do
        if bufname:match(pattern) then
          return true
        end
      end
      return false
    end

    local function apply_bigfile_optimizations(buf, win)
      local bufname = vim.api.nvim_buf_get_name(buf)
      local line_count = vim.api.nvim_buf_line_count(buf)
      local size_threshold = 5000 -- lines threshold for bigfile
      local is_heavy = is_heavy_file(bufname)

      if line_count > size_threshold or is_heavy then
        vim.bo[buf].swapfile = false
        vim.bo[buf].undolevels = 100
        vim.b[buf].completion = false
        vim.b[buf].minianimate_disable = true
        vim.b[buf].minihipatterns_disable = true

        pcall(function()
          vim.treesitter.stop(buf)
        end)

        pcall(function()
          local clients = vim.lsp.get_clients({ bufnr = buf })
          for _, client in ipairs(clients) do
            client:buf_detach(buf)
          end
        end)
        vim.b[buf].lsp_disabled = true

        if is_heavy then
          vim.bo[buf].syntax = "off"
        end

        vim.wo[win].foldmethod = "manual"
        vim.wo[win].statuscolumn = ""
        vim.wo[win].conceallevel = 0
        vim.wo[win].spell = false
        vim.wo[win].list = false
        vim.wo[win].cursorline = false
        vim.wo[win].cursorcolumn = false
        vim.wo[win].colorcolumn = ""
        vim.wo[win].signcolumn = "no"

        if vim.fn.exists(":NoMatchParen") ~= 0 then
          vim.cmd([[NoMatchParen]])
        end

        local reason = is_heavy and vim.fn.fnamemodify(bufname, ":t")
          or string.format("%d lines", line_count)
        Snacks.notify.warn(
          ("Heavy diff file (%s). Syntax/LSP/treesitter disabled."):format(
            reason
          ),
          { title = "codediff" }
        )
      end
    end

    local function is_codediff_window(win)
      local tabpage = vim.api.nvim_win_get_tabpage(win)
      local ok, lifecycle = pcall(require, "codediff.ui.lifecycle")
      if not ok then
        return false
      end

      local session = lifecycle.get_session(tabpage)
      if not session then
        return false
      end

      local original_win, modified_win = lifecycle.get_windows(tabpage)
      return win == original_win or win == modified_win
    end

    -- Disable conflicting plugins for ALL diff view windows
    local function setup_diff_window(win, buf)
      vim.b[buf].minidiff_disable = true
      vim.b[buf].gitsigns_head = nil -- Hint to gitsigns this isn't a normal git buffer

      -- Disable fold-imports by opening all folds in this buffer
      vim.wo[win].foldenable = false

      -- Disable features that slow down scrolling for ALL codediff buffers
      vim.b[buf].minianimate_disable = true
      vim.b[buf].minihipatterns_disable = true
      vim.wo[win].cursorline = false
      vim.wo[win].cursorcolumn = false
      vim.wo[win].spell = false

      apply_bigfile_optimizations(buf, win)
    end

    local function setup_diff_keymaps()
      local win = vim.api.nvim_get_current_win()
      local buf = vim.api.nvim_win_get_buf(win)
      if is_codediff_window(win) then
        setup_diff_window(win, buf)
      end
    end

    vim.api.nvim_create_autocmd({ "WinEnter", "BufWinEnter" }, {
      callback = function()
        -- Defer to ensure plugin has set up the window marker
        vim.schedule(setup_diff_keymaps)
      end,
    })

    -- codediff echoes "Hunk N of M"; noice's mini view holds it 7s, so drop it when a file loads.
    vim.api.nvim_create_autocmd("User", {
      pattern = "CodeDiffFileSelect",
      callback = function()
        pcall(function()
          require("noice").cmd("dismiss")
        end)
      end,
    })

    -- Quit nvim when codediff tab closes (if in a dedicated diff window)
    vim.api.nvim_create_autocmd("TabClosed", {
      callback = function()
        if vim.g.quit_after_diff then
          local ok, lifecycle = pcall(require, "codediff.ui.lifecycle")
          if ok then
            -- Small delay to let the tab fully close
            vim.defer_fn(function()
              local has_session = false
              for _, tabpage in ipairs(vim.api.nvim_list_tabpages()) do
                if lifecycle.get_session(tabpage) then
                  has_session = true
                  break
                end
              end
              if not has_session then
                vim.cmd("qa")
              end
            end, 100)
          end
        end
      end,
    })
  end,
}

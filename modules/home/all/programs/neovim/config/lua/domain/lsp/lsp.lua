vim.lsp.log.set_level("warn")
-- Keep Tree-sitter colors stable when language servers attach.
vim.lsp.semantic_tokens.enable(false)

vim.diagnostic.config({
  virtual_text = false,
  underline = true,
  update_in_insert = false,
  severity_sort = true,
  float = {
    focusable = true,
    style = "minimal",
    border = "rounded",
  },
  -- These stay defined even though the gutter does not draw them:
  -- tiny-inline-diagnostic reads them via `use_icons_from_diagnostic` for the
  -- inline pills, and falls back to bare letters ("W") without them.
  -- plugin/signcol.lua is what keeps them out of the sign column.
  signs = {
    text = {
      [vim.diagnostic.severity.ERROR] = "󱍷 ",
      [vim.diagnostic.severity.WARN] = "󰀪 ",
      [vim.diagnostic.severity.INFO] = "󰋽 ",
      [vim.diagnostic.severity.HINT] = "󰌶 ",
    },
  },
})

vim.keymap.set("n", "<leader>l", function()
  local enabled = vim.lsp.inlay_hint.is_enabled()
  vim.lsp.inlay_hint.enable(not enabled)
  print("Inlay hints " .. (enabled and "disabled" or "enabled"))
end, { desc = "Toggle Inlay Hints" })

local function diagnostic_jump_next(severity)
  vim.diagnostic.jump({ count = 1, severity = severity, buffer = 0 })
end

local function diagnostic_jump_prev(severity)
  vim.diagnostic.jump({ count = -1, severity = severity, buffer = 0 })
end

vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(args)
    local bufnr = args.buf

    local function buf_map(mode, keys, rhs, desc)
      for _, lhs in ipairs(type(keys) == "table" and keys or { keys }) do
        vim.keymap.set(
          mode,
          lhs,
          rhs,
          { buffer = bufnr, silent = true, desc = desc }
        )
      end
    end

    -- K (hover) is a Neovim default. gk stays the display-line motion.
    buf_map("n", "<leader>sk", vim.lsp.buf.hover, "Hover documentation")
    buf_map(
      "n",
      { "gi", "<leader>si" },
      vim.lsp.buf.implementation,
      "Go to implementation"
    )
    buf_map(
      "n",
      { "gK", "<leader>ss" },
      vim.lsp.buf.signature_help,
      "Signature help"
    )

    buf_map(
      "n",
      { "gy", "<leader>st" },
      "<cmd>Lspsaga goto_type_definition<cr>",
      "Go to type definition"
    )
    buf_map(
      "n",
      { "gd", "<leader>sd" },
      "<cmd>Lspsaga goto_definition<cr>",
      "Go to definition"
    )
    -- grr, not gr: a bare gr waits on Neovim's default grn/gra/grr/gri maps.
    buf_map(
      "n",
      { "grr", "<leader>sf" },
      "<cmd>Lspsaga finder<cr>",
      "Find references"
    )
    buf_map(
      "n",
      { "gp", "<leader>sp" },
      "<cmd>Lspsaga peek_definition<cr>",
      "Peek definition"
    )
    buf_map(
      "n",
      { "<leader>rn", "<leader>sr" },
      "<cmd>Lspsaga rename<cr>",
      "Rename symbol"
    )

    -- Diagnostic navigation
    buf_map("n", "[d", function()
      diagnostic_jump_prev(vim.diagnostic.severity.ERROR)
    end, "Prev error")
    buf_map("n", "]d", function()
      diagnostic_jump_next(vim.diagnostic.severity.ERROR)
    end, "Next error")
    buf_map("n", "[g", diagnostic_jump_prev, "Prev diagnostic")
    buf_map("n", "]g", diagnostic_jump_next, "Next diagnostic")

    -- Call hierarchy
    buf_map(
      "n",
      "<leader>sc",
      "<cmd>Lspsaga incoming_calls<cr>",
      "Incoming calls"
    )
    buf_map(
      "n",
      "<leader>so",
      "<cmd>Lspsaga outgoing_calls<cr>",
      "Outgoing calls"
    )

    buf_map(
      { "n", "v" },
      { "<leader>ca", "<leader>sa" },
      "<cmd>Lspsaga code_action<cr>",
      "Code action"
    )
  end,
})

-- blink.cmp's plugin/ script merges its completion capabilities into "*".
vim.lsp.config("*", { root_markers = { ".git" } })

for server, config in pairs(require("domain.lsp.servers")) do
  vim.lsp.config(server, config)
  vim.lsp.enable(server)
end

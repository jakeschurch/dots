local which_key = require("which-key")
local ignored_filetypes = require("lib.utils").ignored_filetypes

which_key.setup({
  preset = "helix",
  delay = function(ctx)
    return ctx.plugin and 0 or 160
  end,
  plugins = {
    marks = false,
    registers = false,
    spelling = {
      enabled = true,
      suggestions = 10,
    },
  },
  icons = {
    keys = { Space = "SPC", CR = "RET", Tab = "TAB" },
  },
  keys = {
    scroll_down = "<c-j>",
    scroll_up = "<c-k>",
  },
  triggers = {
    { "<leader>", mode = { "n", "x" } },
    { "<C-w>", mode = "n" },
    { "g", mode = "n" },
  },
  disable = {
    ft = ignored_filetypes,
  },
})

which_key.add({
  { "<leader>b", group = "buffers" },
  { "<leader>g", group = "git" },
  { "<leader>h", group = "hunks / directory" },
  { "<leader>m", group = "wiki files" },
  { "<leader>r", group = "rename" },
  { "<leader>s", group = "LSP" },
  { "<leader>t", group = "toggles" },
  { "<leader>w", group = "wiki navigation" },
  { "<leader>e", desc = "Open dashboard" },
  { "<leader>ml", desc = "Insert Markdown link", mode = { "n", "x" } },
  { "<leader>q", desc = "Toggle quickfix list" },
  {
    "<leader>?",
    function()
      which_key.show({ global = false })
    end,
    desc = "Show buffer-local keymaps",
  },
  { "<leader>gf", "<cmd>0Gclog<CR>", desc = "Git file history" },
  { "<leader>gl", "<cmd>Gclog<CR>", desc = "Git log" },
})

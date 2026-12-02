vim.keymap.set(
  "n",
  "<leader>d",
  "<cmd>Trouble diagnostics toggle filter.buf=0<cr>",
  { silent = true, noremap = true, desc = "Toggle buffer diagnostics" }
)

require("trouble").setup({
  auto_close = true,
  auto_preview = true,
})

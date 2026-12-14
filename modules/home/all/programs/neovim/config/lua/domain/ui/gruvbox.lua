require("gruvbox").setup({
  terminal_colors = true, -- add neovim terminal colors
  undercurl = true,
  underline = true,
  bold = true,
  italic = {
    strings = false,
    emphasis = true,
    comments = true,
    operators = true,
    folds = true,
  },
  strikethrough = true,
  invert_selection = false,
  invert_signs = false,
  invert_tabline = true,
  invert_intend_guides = false,
  inverse = false, -- invert background for search, diffs, statuslines and errors
  contrast = "soft",
  palette_overrides = vim.g.gruvbox_palette or {},
  overrides = {},
  dim_inactive = false,
  transparent_mode = false,
})

vim.cmd([[
colorscheme gruvbox

highlight clear SignColumn
]])

vim.api.nvim_set_hl(0, "SpellBad", {
  undercurl = true,
  sp = require("lib.palette").red,
})

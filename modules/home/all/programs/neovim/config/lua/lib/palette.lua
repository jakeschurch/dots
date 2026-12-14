-- Single source of colour for the pills, winbar, lspsaga and TODO highlights.
--
-- Values are read out of the active colorscheme rather than hardcoded, so
-- swapping schemes needs no edits here. The fallbacks are gruvbox soft dark,
-- for the window before a scheme has loaded. Indexing goes through a cache
-- that ColorScheme clears, because lualine bakes colours in at setup time and
-- has to be able to re-read them.

local M = {}

local function hl(name, attr, fallback)
  local ok, group = pcall(vim.api.nvim_get_hl, 0, { name = name, link = false })
  local value = ok and group and group[attr]
  return value and string.format("#%06x", value) or fallback
end

function M.build()
  local p = require("gruvbox").palette
  return {
    bg0 = hl("Normal", "bg", p.dark0_soft),
    bg1 = hl("CursorLine", "bg", p.dark1),
    bg2 = hl("Pmenu", "bg", p.dark2),
    bg3 = hl("PmenuSel", "bg", p.dark3),

    fg1 = hl("Normal", "fg", p.light1),
    fg4 = hl("LineNr", "fg", p.light4),
    gray = hl("Comment", "fg", p.gray),

    red = hl("DiagnosticError", "fg", p.bright_red),
    yellow = hl("DiagnosticWarn", "fg", p.bright_yellow),
    blue = hl("DiagnosticInfo", "fg", p.bright_blue),
    aqua = hl("DiagnosticHint", "fg", p.bright_aqua),
    green = hl("String", "fg", p.bright_green),
    purple = hl("@variable.parameter", "fg", p.bright_purple),
    orange = hl("@module", "fg", p.bright_orange),
    accent = hl("@keyword", "fg", p.bright_orange),
  }
end

local cache

local function colors()
  if not cache then
    cache = M.build()
  end
  return cache
end

function M.refresh()
  cache = nil
  return colors()
end

vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("palette", { clear = true }),
  callback = function()
    cache = nil
  end,
  desc = "Re-read the palette from the new colorscheme",
})

return setmetatable(M, {
  __index = function(_, key)
    return colors()[key]
  end,
})

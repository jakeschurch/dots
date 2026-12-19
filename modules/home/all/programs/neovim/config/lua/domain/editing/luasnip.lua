local ls = require("luasnip")

ls.setup({
  enable_autosnippets = true,
})

require("luasnip.loaders.from_snipmate").lazy_load()
require("luasnip.loaders.from_vscode").lazy_load()

vim.keymap.set({ "i", "s" }, "<C-J>", function()
  ls.jump(1)
end, { silent = true })
vim.keymap.set({ "i", "s" }, "<C-K>", function()
  ls.jump(-1)
end, { silent = true })

local s = ls.snippet
local f = ls.function_node

local function gen_date_snippets()
  local snippets = {}
  local target_dates = {
    "yesterday",
    "today",
    "tomorrow",
    "next monday",
    "next tuesday",
    "next wednesday",
    "next thursday",
    "next friday",
    "next week",
    "next month",
    "last monday",
    "last tuesday",
    "last wednesday",
    "last thursday",
    "last friday",
    "last week",
    "last month",
  }

  for _, target_date in pairs(target_dates) do
    table.insert(
      snippets,
      s({
        trig = "@" .. target_date:gsub(" ", "-"),
        wordTrig = false,
      }, {
        f(function()
          return vim.fn.trim(
            vim.fn.system({ "date", "-d", target_date, "+%Y-%m-%d" })
          )
        end, {}),
      })
    )
  end

  return snippets
end

-- Snippets
ls.add_snippets("all", gen_date_snippets(), { type = "autosnippets" })

local parse = ls.parser.parse_snippet
local auto = { type = "autosnippets" }
ls.add_snippets("rust", { parse("@doc", "/// $0") }, auto)
ls.add_snippets("elixir", { parse("@doc", '@doc """\n$0\n"""') }, auto)
ls.add_snippets("go", { parse("@err", "if err != nil {\n\t$0\n}") }, auto)
ls.add_snippets(
  "nix",
  { parse("@inherit", "inherit (${1:source}) ${2:attribute};$0") },
  auto
)
ls.add_snippets("markdown", { parse("@task", "- [ ] $0") }, auto)
ls.add_snippets("all", {
  s(
    "@now",
    f(function()
      return os.date("%Y-%m-%d %H:%M:%S")
    end, {})
  ),
}, auto)

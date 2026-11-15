-- gitgood.lua config. Auto-loaded by get_plugins (lua/plugin/**/*.lua).

-- Local dev checkout wins over the pinned store copy (no rebuild needed: nvim/lua
-- is an out-of-store symlink). Delete this block to go back to the pinned plugin.
local dev = vim.fn.expand("~/Projects/gitgood.lua")
if vim.uv.fs_stat(dev) then
  vim.opt.rtp:prepend(dev)
end

require("gitgood").setup({
  cache = { disk = true }, -- persist sha-keyed file blobs to ~/.cache/nvim/gitgood
  -- Gitea/Forgejo repos: provider = "gitea", plus export GITEA_TOKEN (or gitea.token).
  -- provider = "gitea",
})

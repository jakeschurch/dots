require("render-markdown").setup({
  completions = { blink = { enabled = true } },
  file_types = { "markdown", "vimwiki", "help" },
  -- Stay rendered in every mode so typing does not flip the whole buffer back
  -- to raw text; anti_conceal still shows the cursor line raw for editing.
  render_modes = true,
  quote = {
    enabled = true,
    repeat_linebreak = true,
    icon = "|",
    highlight = "RenderMarkdownQuote",
  },
  heading = {
    sign = false,
    position = "inline",
    width = "block",
  },
  checkbox = {
    checked = { scope_highlight = "@markup.strikethrough" },
  },
  -- Leave fenced and inline code as plain text.
  code = { enabled = false },
  dash = {
    width = 15,
  },
  indent = {
    skip_heading = true,
  },
  bullet = {
    icons = { "●", "○", "◆", "◇" },
  },
  latex = { enabled = false },
  -- Level 2 shows link replacement characters. Level 3 hides them too.
  win_options = {
    conceallevel = { default = 2, rendered = 2 },
    concealcursor = { default = "", rendered = "" },
  },
  -- Only applies to real link nodes — `<url>` and `[text](url)`. A bare pasted
  -- URL is plain inline text to the parser; domain/notes/inline.lua covers it.
  link = {
    custom = {
      shortcut = { pattern = "app%.shortcut%.com", icon = "󰓹 " },
      github = { pattern = "github%.com", icon = " " },
      terraform = { pattern = "registry%.terraform%.io", icon = "󱁢 " },
      aws = { pattern = "aws%.amazon%.com", icon = " " },
      k8s = { pattern = "kubernetes%.io", icon = "󱃾 " },
    },
  },
})

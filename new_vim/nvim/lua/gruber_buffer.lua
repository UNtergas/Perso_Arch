-- Gruber Darker colours (https://elpa.nongnu.org/nongnu/gruber-darker-theme.html, palette from its nvim port) for the TEXT of the buffer only:
-- comments, strings, keywords, functions, types, constants, variables. Everything else keeps the current theme: the background (#1b1a1a),
-- statusline, brackets / delimiters (and rainbow-delimiters), popups, borders, cursor line, search, diagnostics, git signs.
-- Off by default. :BufferTheme gruber turns it on (through the tender ColorScheme hook in init.lua), :BufferTheme tender turns it off.
local M = {}

local c = {
  fg = "#ddd7cc", fg1 = "#ddd7cc", -- halfway between the terminal white #d4cec4 and the statusline path white #e6e0d4
  red = "#f43841", green = "#73d936", yellow = "#ffdd33", brown = "#cc8c3c",
  quartz = "#95a99f", niagara = "#96a6c8", wisteria = "#b49cff",
}

function M.apply()
  if vim.g.buffer_theme ~= "gruber" then return end -- off by default: tender's own colours
  local set = vim.api.nvim_set_hl
  local function fg(group, color, extra) set(0, group, vim.tbl_extend("force", { fg = color }, extra or {})) end
  -- the editor text colour; the background stays as the current theme set it
  -- brackets / delimiters keep exactly their current colours: Delimiter links to Special, so pin the resolved colour first
  local keep = {}
  for _, g in ipairs({ "Delimiter", "@punctuation", "@punctuation.bracket", "@punctuation.delimiter", "@punctuation.special" }) do
    keep[g] = vim.api.nvim_get_hl(0, { name = g, link = false })
  end
  local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
  set(0, "Normal", { fg = c.fg, bg = normal.bg })

  local map = {
    [c.brown] = { "Comment", "@comment", "SpecialComment", "Todo" },
    [c.green] = { "String", "Character", "@string", "@string.regexp", "@character", "@markup.raw" },
    [c.yellow] = { "Statement", "Keyword", "Conditional", "Repeat", "Label", "Exception", "@keyword", "@keyword.function",
      "@keyword.return", "@keyword.conditional", "@keyword.repeat", "@keyword.exception", "@keyword.import", "@keyword.operator",
      "@keyword.modifier", "@keyword.type", "@keyword.coroutine", "@keyword.directive", "@function.builtin", "@variable.builtin",
      "@constant.builtin", "@module.builtin", "@type.builtin" },
    [c.niagara] = { "Function", "@function", "@function.call", "@function.method", "@function.method.call", "@constructor" },
    [c.quartz] = { "Constant", "Number", "Boolean", "Float", "Type", "StorageClass", "Structure", "Typedef", "PreProc", "Include",
      "Define", "Macro", "PreCondit", "@constant", "@number", "@number.float", "@boolean", "@type", "@type.definition", "@module",
      "@attribute", "@label", "@keyword.directive.define" },
    [c.fg1] = { "Identifier", "@variable.member", "@property" },
    [c.wisteria] = { "SpecialChar", "@string.escape", "@string.special", "@character.special", "@variable", "@variable.parameter", "@parameter" }, -- variables: a vivid lilac (Gruber's wisteria #9e95c7, pushed brighter), so they stand out from the plain text (also inside "$VAR" strings)
  }
  for color, groups in pairs(map) do
    for _, g in ipairs(groups) do fg(g, color) end
  end
  for _, g in ipairs({ "Operator", "@operator" }) do fg(g, c.fg) end -- (fg and fg1 may be the same colour, so not a second table key)
  for g, h in pairs(keep) do
    if next(h) == nil then
      h = vim.api.nvim_get_hl(0, { name = "Delimiter", link = false })
    end
    set(0, g, h)
  end
end

vim.api.nvim_create_user_command("BufferTheme", function(opts)
  local name = opts.args
  if name ~= "gruber" and name ~= "tender" then
    vim.notify("BufferTheme: gruber or tender", vim.log.levels.WARN)
    return
  end
  vim.g.buffer_theme = name
  vim.cmd.colorscheme("tender") -- reloads the scheme; the hook in init.lua re-applies (or skips) the Gruber colours
end, {
  nargs = 1,
  complete = function(arg) return vim.tbl_filter(function(t) return t:find(arg, 1, true) == 1 end, { "gruber", "tender" }) end,
  desc = "Buffer text colours: Gruber Darker or tender's own",
})

return M

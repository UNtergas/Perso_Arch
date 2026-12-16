vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- Core
vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.mouse = "a"
vim.opt.termguicolors = true
-- vim.tbl_flatten is deprecated (use vim.iter(t):flatten()): flash.nvim's treesitter jump still calls it and pops the warning. Same result, no warning.
vim.tbl_flatten = function(t) return vim.iter(t):flatten(math.huge):totable() end
vim.opt.ignorecase = true
vim.opt.smartcase = true
vim.opt.signcolumn = "yes:1"
vim.opt.updatetime = 25
vim.opt.clipboard = "unnamedplus"

-- Indentation: 4 spaces by default (easier to read). 2 where the language's convention is 2: TypeScript / JavaScript / JSON
-- (Prettier's default and the projects' tabWidth), HTML / CSS / SCSS / Less, YAML, Ruby, Scala, Dart, Elixir. Go keeps tabs
-- (its filetype plugin). A project's .editorconfig overrides all of this.
vim.opt.tabstop = 4
vim.opt.shiftwidth = 4
vim.opt.softtabstop = 4
vim.opt.expandtab = true
vim.opt.smartindent = true
vim.api.nvim_create_autocmd("FileType", {
  pattern = {
    "typescript", "typescriptreact", "javascript", "javascriptreact", "json", "jsonc",
    "html", "css", "scss", "less", "yaml", "ruby", "scala", "dart", "elixir",
  },
  callback = function(ev)
    vim.bo[ev.buf].tabstop, vim.bo[ev.buf].shiftwidth, vim.bo[ev.buf].softtabstop = 2, 2, 2
  end,
})

-- Indent size picker: the "Spaces: 4" segment in the statusline (click it) or SPC t i. It changes the size for every file
-- of this session (nothing is rewritten, only the options change). A buffer whose .editorconfig sets indent_size /
-- indent_style / tab_width is left alone, so a project's .editorconfig always wins.
local function editorconfig_indent(buf)
  local ec = vim.b[buf].editorconfig
  return type(ec) == "table" and (ec.indent_size or ec.indent_style or ec.tab_width) ~= nil
end
local function set_indent(buf, size, tabs)
  vim.bo[buf].tabstop, vim.bo[buf].shiftwidth, vim.bo[buf].softtabstop = size, size, size
  vim.bo[buf].expandtab = not tabs
end
function _G.indent_label()
  local sw = vim.bo.shiftwidth > 0 and vim.bo.shiftwidth or vim.bo.tabstop
  return (vim.bo.expandtab and "SPC:" or "TAB:") .. sw
end
local function each_file_buffer(fn)
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(b) and vim.bo[b].buftype == "" and not editorconfig_indent(b) then fn(b) end
  end
end
function _G.indent_apply(size, tabs)
  vim.g.indent_override = { size = size, tabs = tabs }
  vim.go.tabstop, vim.go.shiftwidth, vim.go.softtabstop, vim.go.expandtab = size, size, size, not tabs -- vim.go: global only, a plain :set would also overwrite the current buffer
  each_file_buffer(function(b) set_indent(b, size, tabs) end)
  vim.cmd.redrawstatus()
end
function _G.indent_reset() -- back to the defaults: 4 spaces, 2 for the languages in the FileType rule above, filetype plugins (Go tabs)
  vim.g.indent_override = nil
  vim.go.tabstop, vim.go.shiftwidth, vim.go.softtabstop, vim.go.expandtab = 4, 4, 4, true
  each_file_buffer(function(b)
    vim.api.nvim_buf_call(b, function() -- in the buffer, so the filetype plugins and the TypeScript rule hit this one
      vim.cmd("setlocal tabstop< shiftwidth< softtabstop< expandtab<")
      vim.api.nvim_exec_autocmds("FileType", { buffer = b })
    end)
  end)
  vim.cmd.redrawstatus()
end
function _G.indent_choose()
  local items = {
    { "Spaces: 2", 2, false }, { "Spaces: 4", 4, false }, { "Spaces: 8", 8, false }, { "Tabs: 4", 4, true },
    { "Default (4, web / TS / YAML / Ruby 2)" },
  }
  vim.ui.select(items, {
    prompt = "Indent size (all files, .editorconfig wins)",
    format_item = function(i) return i[1] end,
  }, function(choice)
    if not choice then return end
    if choice[2] then _G.indent_apply(choice[2], choice[3]) else _G.indent_reset() end
  end)
end
vim.api.nvim_create_autocmd("FileType", { -- a picked size also applies to files opened later
  callback = function(ev)
    local o = vim.g.indent_override
    if o and vim.bo[ev.buf].buftype == "" and not editorconfig_indent(ev.buf) then set_indent(ev.buf, o.size, o.tabs) end
  end,
})
vim.keymap.set("n", "<leader>ti", function() _G.indent_choose() end, { desc = "Indent size (spaces / tabs)" })
vim.keymap.set("n", "<leader>tc", function() vim.o.cmdheight = vim.o.cmdheight == 0 and 1 or 0 end, { desc = "Command-line row on / off" })
vim.keymap.set("n", "<leader>tr", function() vim.o.relativenumber = not vim.o.relativenumber end, { desc = "Relative line numbers on / off" })
-- SPC t b: git blame of the current line, as a gray note at the end of the line (author, date, message); again to hide it
vim.keymap.set("n", "<leader>tb", function()
  require("gitsigns").toggle_current_line_blame()
  local on = require("gitsigns.config").config.current_line_blame
  vim.notify("Git blame on the line: " .. (on and "on" or "off"))
end, { desc = "Git blame of the current line on / off" })
-- The blame note is virtual text and Neovim does not wrap it: what does not fit in the window is cut off. So the text is built to
-- fit: the room left after the line itself, with the commit message cut short and ended with an ellipsis.
local function relative_time(t)
  local d = os.time() - t
  local units = { { 31536000, "year" }, { 2592000, "month" }, { 604800, "week" }, { 86400, "day" }, { 3600, "hour" }, { 60, "minute" } }
  for _, u in ipairs(units) do
    if d >= u[1] then
      local n = math.floor(d / u[1])
      return n .. " " .. u[2] .. (n > 1 and "s" or "") .. " ago"
    end
  end
  return "just now"
end
function _G.git_blame_format(user, info) -- user is YOUR git user.name; the commit's author is info.author
  local info_w = vim.fn.getwininfo(vim.api.nvim_get_current_win())[1]
  local room = info_w.width - info_w.textoff - (vim.fn.virtcol("$") - 1) - 3 -- 3: the space before the note and a margin
  local text
  if info.sha and info.sha:match("^0+$") then
    text = "You, not committed yet"
  else
    text = (info.author == user and "You" or info.author) .. ", " .. relative_time(info.author_time) .. " - " .. (info.summary or "")
  end
  if room < 12 then return {} end -- no room at all: show nothing instead of a stub
  if vim.fn.strdisplaywidth(text) > room then
    text = vim.fn.strcharpart(text, 0, room - 1) .. "\u{2026}"
  end
  return { { " " .. text, "GitSignsCurrentLineBlame" } }
end
local function blame_colors() vim.api.nvim_set_hl(0, "GitSignsCurrentLineBlame", { fg = "#69676c", italic = true }) end
blame_colors()
vim.api.nvim_create_autocmd("ColorScheme", { callback = function() vim.schedule(blame_colors) end })

-- Wrapping (Emacs: soft word wrap)
vim.opt.wrap = true
vim.opt.linebreak = true
vim.opt.breakindent = true
vim.opt.undofile = true

-- Folding: treesitter folds, arrow in the gutter on the line a fold starts
-- (a custom statuscolumn, because the built-in fold column prints depth digits)
vim.opt.foldcolumn = "0"
vim.opt.foldlevel = 99
vim.opt.foldlevelstart = 99
vim.opt.foldmethod = "expr"
vim.opt.foldexpr = "v:lua.vim.treesitter.foldexpr()"
vim.opt.foldtext = "" -- show the folded line itself, highlighted
vim.opt.fillchars = { fold = " ", eob = "~" }
-- the ~ below the last line: the theme paints it almost the background colour, so give it a dark grey that shows
vim.api.nvim_create_autocmd("ColorScheme", { callback = function() vim.api.nvim_set_hl(0, "EndOfBuffer", { fg = "#69676c" }) end })

-- current line: a faint band, only a small step up from the page (#1b1a1a). Picker lists keep the stronger
-- grey, since their selected row is drawn with CursorLine too.
vim.opt.cursorline = true
vim.opt.cursorlineopt = "line" -- the line number already has its own colour (statuscolumn)
local function cursorline_colors()
  vim.api.nvim_set_hl(0, "CursorLine", { bg = "#2b2a28" })
  vim.api.nvim_set_hl(0, "SnacksPickerListCursorLine", { bg = "#323232" })
end
vim.api.nvim_create_autocmd("ColorScheme", { callback = function() vim.schedule(cursorline_colors) end })

require("lsp_state").setup() -- server state in the statusline, SPC r l restarts

-- git marks in the sign column: tender green / yellow / red
local function git_colors()
  local set = vim.api.nvim_set_hl
  set(0, "GitSignsAdd", { fg = "#7bd88f", bold = true })
  set(0, "GitSignsUntracked", { fg = "#7bd88f", bold = true })
  set(0, "GitSignsChange", { fg = "#fce566", bold = true })
  set(0, "GitSignsChangedelete", { fg = "#fce566", bold = true })
  set(0, "GitSignsDelete", { fg = "#fc618d", bold = true })
  set(0, "GitSignsTopdelete", { fg = "#fc618d", bold = true })
  for _, n in ipairs({ "Add", "Change", "Delete", "Topdelete", "Changedelete" }) do
    set(0, "GitSignsStaged" .. n, { fg = "#4c7a58", bold = true })
  end
end
git_colors()
vim.api.nvim_create_autocmd("ColorScheme", { callback = function() vim.schedule(git_colors) end })

-- Better Comments (like the VS Code extension): "// ! alert" red, "// ? query" blue, "// * highlight" green, TODO / FIXME orange,
-- "// // old code" grey and struck through. lua/better_comments.lua; :BetterComments turns it on / off.
require("better_comments").setup()

function _G.fold_icon()
  if vim.v.virtnum ~= 0 then return " " end
  local l = vim.v.lnum
  if vim.fn.foldclosed(l) == l then return "\u{f054}" end -- closed: chevron right
  local lvl = vim.fn.foldlevel(l)
  if lvl > 0 and lvl > vim.fn.foldlevel(l - 1) then return "\u{f078}" end -- open fold starts here
  return " "
end
function _G.fold_click()
  local m = vim.fn.getmousepos()
  vim.api.nvim_win_set_cursor(0, { m.line, 0 })
  pcall(vim.cmd, "normal! za")
end
-- the cursor line's number (in the active window) uses CursorLineNr, which follows the mode colour; the others use LineNr
vim.opt.statuscolumn = "%@v:lua.fold_click@%{v:lua.fold_icon()}%X %s%=%{%v:relnum==0&&g:actual_curwin==win_getid()?'%#CursorLineNr#':'%#LineNr#'%}%l "
-- With 'relativenumber' on, every cursor move redraws the whole number column; with it off nvim only redraws the lines that changed, so the
-- highlighted (cursor line) number stayed on the old line. Redraw the status column ourselves when it is off.
vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
  callback = function()
    if not vim.o.relativenumber and vim.api.nvim_win_get_config(0).relative == "" then vim.api.nvim__redraw({ win = 0, statuscolumn = true }) end
  end,
})
vim.api.nvim_create_autocmd("WinEnter", {
  callback = function()
    -- not for floating windows (the completion menu, hovers ...): redrawing every window for each of those made the statusline flicker
    if vim.o.relativenumber or vim.api.nvim_win_get_config(0).relative ~= "" then return end
    vim.api.nvim__redraw({ statuscolumn = true })
  end,
})

-- keep the cursor a few lines from the edge: the sticky function header
-- (treesitter-context) needs room above the cursor to show
vim.opt.scrolloff = 5
-- No command-line row: the mode word is in lualine, pending keys, the recent keys and the macro indicator are in the tab row, messages are toasts (noice -> nvim-notify),
-- ":" and "/" are the noice popup. SPC t c brings the row back (and takes it away again).
vim.opt.cmdheight = 0
vim.opt.showmode = false
vim.opt.showcmd = true
vim.opt.showcmdloc = "tabline" -- pending keys (d, 2, "a ...) are drawn by the keys block of the tab row (buffer_tabline); %S itself is not used there
vim.opt.laststatus = 3 -- global statusline (lualine globalstatus = true); set early so the bar does not jump when lualine loads

-- Dark theme (tender)
vim.opt.background = "dark"
vim.g.health = { style = "float" } -- :checkhealth in a float, not a new tab (one tab per nvim)
-- the float's own q deletes the buffer and leaves an empty float behind; close the window instead
vim.api.nvim_create_autocmd("FileType", {
  pattern = "checkhealth",
  callback = function(ev) vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = ev.buf, nowait = true }) end,
})

-- lazy.nvim
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"

if not vim.loop.fs_stat(lazypath) then
  vim.fn.system({
    "git",
    "clone",
    "--filter=blob:none",
    "https://github.com/folke/lazy.nvim.git",
    "--branch=stable",
    lazypath,
  })
end

vim.opt.rtp:prepend(lazypath)

-- JS / TS: the filetype's indent function puts the continuation line of a block comment one column left (" * text" + Enter gives
-- "* |" under the "/" instead of " * |"). In a block comment the new line takes the indent of the line above it (one more under a
-- "/*" line); anywhere else the filetype's own function decides.
local function in_block_comment(lnum) -- is line lnum inside /* ... */, its closing line not counted
  for l = lnum, math.max(1, lnum - 300), -1 do
    local t = vim.fn.getline(l)
    if t:find("%*/") then return false end
    if t:find("/%*") then return true end
  end
  return false
end
function _G.comment_indent(orig)
  local prev = vim.v.lnum - 1
  if prev >= 1 and in_block_comment(prev) then
    local t = vim.fn.getline(prev)
    return vim.fn.indent(prev) + (t:match("^%s*/%*") and 1 or 0)
  end
  return vim.fn.eval(orig)
end
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "typescript", "typescriptreact", "javascript", "javascriptreact" },
  callback = function(ev)
    local orig = vim.bo[ev.buf].indentexpr
    if orig ~= "" and not orig:find("comment_indent", 1, true) then
      vim.bo[ev.buf].indentexpr = "v:lua.comment_indent('" .. orig .. "')"
    end
  end,
})

-- Enter right after a lone "/**" gives the whole block, with the cursor on the middle line:
--   /**
--    * |
--    */
-- Pressing Enter inside the block continues it with " * " (formatoptions "r" and "o", set by the filetype plugins). Returns true
-- when it handled the key, so blink's keymap stops there.
-- select item idx of the open blink menu now, and put it in the text one tick later (see the Tab / S-Tab keys of blink below)
function _G.blink_select_idx(idx)
  local l = require("blink.cmp.completion.list")
  local item = l.items[idx]
  l.selected_item_idx = idx
  l.is_explicitly_selected = true
  l.select_emitter:emit({ idx = idx, item = item, items = l.items, context = l.context })
  vim.schedule(function()
    if l.selected_item_idx ~= idx or not item then return end
    require("blink.cmp.completion.trigger").suppress_events_for_callback(function()
      l.undo_preview()
      l.apply_preview(item)
    end)
  end)
end
function _G.docblock_enter()
  local line = vim.api.nvim_get_current_line()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  if not line:match("^%s*/%*%*%s*$") or col < #line:gsub("%s+$", "") then return false end
  local indent = line:match("^%s*")
  vim.schedule(function() -- the text is locked while the key is handled
    vim.api.nvim_buf_set_lines(0, row - 1, row, false, { indent .. "/**", indent .. " * ", indent .. " */" })
    vim.api.nvim_win_set_cursor(0, { row + 1, #indent + 3 })
    vim.cmd("startinsert!")
  end)
  return true
end

require("lazy").setup({

  -- Theme (Alabaster, same as the Emacs config)
  {
    -- Alabaster with its own default colours, no patches. Installed and loaded, but koda-glade (below) is the startup
    -- colour scheme; `:Theme alabaster` switches to it.
    "dchinmay2/alabaster.nvim",
    lazy = false,
    priority = 1000,
    config = function()
      vim.opt.background = "dark"
      -- treesitter highlighting is not on by default for TS/JS
      vim.api.nvim_create_autocmd("FileType", {
        pattern = { "typescript", "typescriptreact", "javascript", "javascriptreact" },
        callback = function(ev) pcall(vim.treesitter.start, ev.buf) end,
      })
    end,
  },

  -- Startup colour scheme: koda-glade (loads after alabaster, priority 1000). Other schemes: :Theme <name>
  {
    "oskarnurm/koda.nvim",
    lazy = false,
    priority = 900,
    config = function()
      -- koda-glade: dim the background a little (its #f7f7f7 is too bright). Every group that uses koda's background
      -- gets the new one; the string/type colours are light, so only a small step (#f3f3f3 keeps strings at about
      -- 3.8:1 contrast). Registered before the scheme loads so it also applies at startup.
      local koda_glade_bg = 0xfafafa -- was 0xf3f3f3; raised because the window is translucent (niri opacity) and blends with the darker wallpaper
      vim.api.nvim_create_autocmd("ColorScheme", {
        pattern = "koda-glade",
        callback = function()
          local normal_bg = vim.api.nvim_get_hl(0, { name = "Normal", link = false }).bg
          if not normal_bg then return end
          for name, hl in pairs(vim.api.nvim_get_hl(0, {})) do
            if hl.bg == normal_bg and not hl.link then
              vim.api.nvim_set_hl(0, name, vim.tbl_extend("force", hl, { bg = koda_glade_bg }))
            end
          end
          -- selection, multicursor (Ctrl-d) and search matches (* and /): koda's selection #e2eeee is barely darker
          -- than the page (1.07:1). The indent-block bands (ibl, 6 pale tints at 30%) sit within ~25 of the page
          -- colour in Lab, so a pale highlight (the old light blue, the pale yellow) disappears on a band of the
          -- same hue. These yellows stay 40+ (Lab) away from the page and from all six bands, text stays readable.
          --   Visual / MultiCursorVisual (linked) : #ecd860  yellow
          --   Search (every other match of *)      : #eedb72  a little lighter, so the selection still wins
          --   CurSearch / IncSearch (current match): #e8b050  amber, the one you are on
          --   LspReference (word under cursor)     : #e6e6e6  neutral grey, so it never competes with the others
          vim.api.nvim_set_hl(0, "Visual", { bg = 0xecd860 })
          vim.api.nvim_set_hl(0, "Search", { bg = 0xeedb72 })
          vim.api.nvim_set_hl(0, "CurSearch", { bg = 0xe8b050 })
          vim.api.nvim_set_hl(0, "IncSearch", { bg = 0xe8b050 })
          for _, n in ipairs({ "LspReferenceText", "LspReferenceRead", "LspReferenceWrite" }) do
            vim.api.nvim_set_hl(0, n, { bg = 0xe6e6e6 })
          end
          -- comments: Alabaster's light comment red (#aa3731), a little softer (#b04a45, 5.1:1 on the page) instead of koda's grey
          vim.api.nvim_set_hl(0, "Comment", { fg = 0xb04a45 })
          vim.api.nvim_set_hl(0, "@comment", { link = "Comment" })
        end,
      })
      vim.cmd.colorscheme("koda-glade")

      -- cursor: normal = deep teal block (same teal as the active window border), insert = deep orange bar (a terminal draws a bar one pixel wide whatever its percentage).
      -- The indent guides are pastel red / yellow / green / blue / purple, so a dark saturated colour cannot get lost in them. Replace = red underline. Terminal must honour cursor colours.
      vim.opt.guicursor = table.concat({
        "n-v-c-sm:block-CursorNormal",
        "i-ci-ve:ver25-CursorInsert",
        "r-cr-o:hor25-CursorReplace",
      }, ",")
      local function cursor_colors()
        vim.api.nvim_set_hl(0, "CursorNormal", { fg = "#1b1a1a", bg = "#8fabc4" })
        vim.api.nvim_set_hl(0, "CursorInsert", { fg = "#1b1a1a", bg = "#eab06e" })
        vim.api.nvim_set_hl(0, "CursorReplace", { fg = "#1b1a1a", bg = "#d98578" })
      end
      cursor_colors()
      vim.api.nvim_create_autocmd("ColorScheme", { callback = cursor_colors })
    end,
  },
  -- Startup colour scheme: tender (dark). Loads after koda (priority 800 < 900). Other schemes: :Theme <name>
  {
    "jacoborus/tender.vim",
    lazy = false,
    priority = 500, -- lowest of the startup schemes, so it loads last and wins
    config = function()
      vim.opt.background = "dark"
      -- tender's own search / selection / cursor groups are faint (white underline, #293b44 on #282828); stronger, tender-coloured ones
      vim.api.nvim_create_autocmd("ColorScheme", {
        pattern = "tender",
        callback = function()
          local set = vim.api.nvim_set_hl
          set(0, "Visual", { bg = "#3d5a6b", bold = true })
          -- the bracket under the cursor and its partner: a filled box (tender's was just red text); no fg, so the rainbow colour stays
          set(0, "MatchParen", { bg = "#5a5346", bold = true })
          set(0, "Search", { bg = "#715b2f", fg = "#ffffff" })
          set(0, "CurSearch", { bg = "#ffc24b", fg = "#282828" })
          set(0, "IncSearch", { bg = "#ffc24b", fg = "#282828" })
          set(0, "LspReferenceText", { bg = "#3a3a3a" })
          set(0, "LspReferenceRead", { bg = "#3a3a3a" })
          set(0, "LspReferenceWrite", { bg = "#3a3a3a" })
          set(0, "VM_Cursor", { bg = "#73cef4", fg = "#282828" })
          set(0, "VM_Extend", { bg = "#3d5a6b" })
          set(0, "VM_Insert", { bg = "#464632" })
          set(0, "VM_Mono", { bg = "#b3deef", fg = "#282828" })
          set(0, "Added", { fg = "#b8c665" })
          -- floating windows (Lspsaga finder / peek / hover, completion menu): neutral grey instead of tender's blue #335261, which hid the text
          -- terminal buffers: tender's "black" (#282828) and "bright black" (#1d1d1d) are almost the background, so zsh autosuggestions,
          -- dimmed output (pnpm run format ...) were invisible. Bright black is the autosuggestion colour: a readable grey.
          vim.g.terminal_color_0 = "#4a4a4a"
          vim.g.terminal_color_8 = "#7a7a7a"
          set(0, "NormalFloat", { fg = "#dadada", bg = "#2b2b2b" })
          set(0, "Pmenu", { fg = "#dadada", bg = "#2b2b2b" })
          set(0, "FloatBorder", { fg = "#6a6a6a", bg = "#2b2b2b" })
          set(0, "PmenuSel", { fg = "#1b1a1a", bg = "#b8c665" }) -- selected completion item: the toned-down green, dark text
          set(0, "Removed", { fg = "#f43753" })
          set(0, "NoiceCmdlinePopupBorder", { fg = "#73cef4" })
          -- strings and imports/decorators/if-else keep tender's own colours (strings #d3b987 yellow, keywords/imports/@decorators #c9d05c green)
          -- strings #d3b987 and every green (if / else, imports, decorators ...) keep tender's own colours (green #c9d05c)
          -- background: tender #282828 -> DMS/terminal/tmux surface #1b1a1a (every group that uses it, so floats/signs/winbar match)
          for name in pairs(vim.api.nvim_get_hl(0, {})) do
            local h = vim.api.nvim_get_hl(0, { name = name, link = false })
            if h.bg == 0x282828 then h.bg = 0x1b1a1a; set(0, name, h) end
          end
          -- optional Gruber Darker colours for the buffer text (lua/gruber_buffer.lua), only after :BufferTheme gruber
          local ok, err = pcall(function() require("gruber_buffer").apply() end)
          if not ok then vim.notify("gruber_buffer: " .. tostring(err), vim.log.levels.WARN) end
        end,
      })
      vim.cmd.colorscheme("tender")
    end,
  },
  -- Startup colour scheme: Monokai Pro Spectrum (dark). Loads last (priority 700 < 800) so it wins over tender. Other schemes: :Theme <name>
  {
    "loctvl842/monokai-pro.nvim",
    lazy = false,
    priority = 700,
    config = function()
      vim.opt.background = "dark"
      require("monokai-pro").setup({ filter = "spectrum" })
      -- background: Spectrum #222222 -> terminal/tmux surface #1b1a1a (every group that uses it, so floats/signs/winbar match)
      vim.api.nvim_create_autocmd("ColorScheme", {
        pattern = "monokai-pro*",
        callback = function()
          for name in pairs(vim.api.nvim_get_hl(0, {})) do
            local h = vim.api.nvim_get_hl(0, { name = name, link = false })
            if h.bg == 0x222222 then h.bg = 0x1b1a1a; vim.api.nvim_set_hl(0, name, h) end
          end
          -- Spectrum's own search / selection groups are faint; stronger ones in the Spectrum accents
          local set = vim.api.nvim_set_hl
          set(0, "Normal", { fg = "#d4cec4", bg = "#1b1a1a" }) -- dimmer text, same as the DMS theme (toaster)
          set(0, "Visual", { bg = "#4a4f5c", bold = true })
          set(0, "Search", { bg = "#6b5d24", fg = "#d4cec4" })
          set(0, "CurSearch", { bg = "#fce566", fg = "#1b1a1a" })
          set(0, "IncSearch", { bg = "#fce566", fg = "#1b1a1a" })
          for _, n in ipairs({ "LspReferenceText", "LspReferenceRead", "LspReferenceWrite" }) do set(0, n, { bg = "#2f2c29" }) end
          set(0, "VM_Cursor", { bg = "#5ad4e6", fg = "#1b1a1a" })
          set(0, "VM_Extend", { bg = "#2f7a88" })
          set(0, "VM_Insert", { bg = "#4a4a2a" })
          set(0, "VM_Mono", { bg = "#5ad4e6", fg = "#1b1a1a" })
          set(0, "Added", { fg = "#7bd88f" })
          set(0, "Removed", { fg = "#fc618d" })
          set(0, "NoiceCmdlinePopupBorder", { fg = "#8fabc4" })
        end,
      })
      vim.cmd.colorscheme("monokai-pro-spectrum")
    end,
  },
  -- Startup colour scheme: kanagawa dragon (priority 650 < 700, loads last so it wins over monokai-pro). Other schemes: :Theme <name>
  {
    "rebelot/kanagawa.nvim",
    lazy = false,
    priority = 650,
    config = function()
      vim.opt.background = "dark"
      require("kanagawa").setup({ theme = "dragon", background = { dark = "dragon" } })
      -- background: dragon #181616 -> DMS surface #1b1a1a; text #eee8de, syntax brighter, same hue, comments grey #7a746a
      vim.api.nvim_create_autocmd("ColorScheme", {
        pattern = "kanagawa*",
        callback = function()
          for name in pairs(vim.api.nvim_get_hl(0, {})) do
            local h = vim.api.nvim_get_hl(0, { name = name, link = false })
            if h.bg == 0x181616 then h.bg = 0x1b1a1a; vim.api.nvim_set_hl(0, name, h) end
          end
          local set = vim.api.nvim_set_hl
          -- everything but comments brighter with the same hue (lightness up, saturation up a lot), so kanagawa's colours stay colours
          local function lighten(c)
            local r, g, b = (math.floor(c / 65536) % 256) / 255, (math.floor(c / 256) % 256) / 255, (c % 256) / 255
            local mx, mn = math.max(r, g, b), math.min(r, g, b)
            local l, d = (mx + mn) / 2, mx - mn
            local h, sat = 0, 0
            if d > 0 then
              sat = d / (1 - math.abs(2 * l - 1))
              if mx == r then h = ((g - b) / d) % 6 elseif mx == g then h = (b - r) / d + 2 else h = (r - g) / d + 4 end
            end
            l = math.min(0.86, l + (1 - l) * 0.4)
            if sat > 0.05 then sat = math.min(0.82, 0.3 + sat * 1.8) end -- dragon's colours are very washed out: lift saturation a lot (Claude-like pastel), greys stay grey
            local c2 = (1 - math.abs(2 * l - 1)) * sat
            local x = c2 * (1 - math.abs(h % 2 - 1))
            local m = l - c2 / 2
            local rr, gg, bb = 0, 0, 0
            if h < 1 then rr, gg, bb = c2, x, 0 elseif h < 2 then rr, gg, bb = x, c2, 0 elseif h < 3 then rr, gg, bb = 0, c2, x
            elseif h < 4 then rr, gg, bb = 0, x, c2 elseif h < 5 then rr, gg, bb = x, 0, c2 else rr, gg, bb = c2, 0, x end
            return math.floor((rr + m) * 255 + 0.5) * 65536 + math.floor((gg + m) * 255 + 0.5) * 256 + math.floor((bb + m) * 255 + 0.5)
          end
          for name in pairs(vim.api.nvim_get_hl(0, {})) do
            local h = vim.api.nvim_get_hl(0, { name = name, link = false })
            if h.fg and not name:lower():find("comment", 1, true) then h.fg = lighten(h.fg); set(0, name, h) end
          end
          set(0, "Normal", { fg = "#eee8de", bg = "#1b1a1a" })
          set(0, "Comment", { fg = "#7a746a", italic = true }) -- dim warm grey, clearly below the text
          set(0, "@comment", { link = "Comment" })
          set(0, "Visual", { bg = "#4a443d", bold = true })
          set(0, "Search", { bg = "#5a4f2a", fg = "#d4cec4" })
          set(0, "CurSearch", { bg = "#e0d48e", fg = "#1b1a1a" })
          set(0, "IncSearch", { bg = "#e0d48e", fg = "#1b1a1a" })
          for _, n in ipairs({ "LspReferenceText", "LspReferenceRead", "LspReferenceWrite" }) do set(0, n, { bg = "#2f2c29" }) end
        end,
      })
      vim.cmd.colorscheme("kanagawa-dragon")
    end,
  },
  -- Startup colour scheme: hybrid (priority 600 < 650, loads last so it wins over kanagawa). Background hybrid #1d1f21 -> DMS surface #1b1a1a. Other schemes: :Theme <name>
  {
    "w0ng/vim-hybrid",
    lazy = false,
    priority = 600,
    config = function()
      vim.opt.background = "dark"
      vim.api.nvim_create_autocmd("ColorScheme", {
        pattern = "hybrid",
        callback = function()
          for name in pairs(vim.api.nvim_get_hl(0, {})) do
            local h = vim.api.nvim_get_hl(0, { name = name, link = false })
            if h.bg == 0x1d1f21 then h.bg = 0x1b1a1a; vim.api.nvim_set_hl(0, name, h) end
          end
          vim.api.nvim_set_hl(0, "Normal", { fg = "#c5c8c6", bg = "#1b1a1a" })
        end,
      })
      vim.cmd.colorscheme("hybrid")
    end,
  },
  -- active window tracking: the border around the focused window is drawn thick in the same deep teal as the active
  -- tmux pane border. Backgrounds stay as they are. Loads on the first WinLeave, i.e. once there is a split.
  {
    "nvim-zh/colorful-winsep.nvim",
    event = "WinLeave",
    opts = {
      border = "bold",
      colors = { "#8fabc4" },
      animate = { enabled = false },
      excluded_ft = { "packer", "TelescopePrompt", "mason", "lazy" },
    },
  },
  -- installed but NOT loaded at startup; switch with :Theme onedark-<style>
  { "navarasu/onedark.nvim", lazy = true },

  -- Treesitter
  {
    "nvim-treesitter/nvim-treesitter",
    branch = "main", -- rewrite: needs nvim 0.12+ and tree-sitter-cli 0.26.1+ (cargo install tree-sitter-cli --locked)
    lazy = false, -- main does not support lazy-loading
    enabled = not vim.g.vscode,
    build = ":TSUpdate",

    config = function()
      -- no-op for parsers already installed; runs async
      require("nvim-treesitter").install({
        "lua",
        "c",
        "cpp",
        "javascript",
        "typescript",
        "tsx",
        "python",
        "java",
        "rust",
        "json",
        "html",
        "css",
        "bash",
        "dockerfile",
        "fish",
        "go",
        "graphql",
        "luadoc",
        "markdown",
        "markdown_inline",
        "php",
        "printf",
        "scss",
        "toml",
        "vim",
        "vimdoc",
        "yaml",
      })
    end,
  },

  -- Completion
  {
    "saghen/blink.cmp",
    version = "1.*",
    enabled = not vim.g.vscode,

    opts = {
	keymap = {
	  preset = "default",

	  ["<C-j>"] = {
	    "select_next",
	    "fallback",
	  },

	  -- Ctrl-k: show the signature of the function being typed (parameters, current one highlighted); again hides it.
	  -- Alt-q hides it too (and, with no signature open, falls back to the global "close popups"). Shown by hand only.
	  ["<C-k>"] = { "show_signature", "hide_signature", "fallback" },
	  ["<M-q>"] = { "hide_signature", "fallback" },

	  ["<CR>"] = {
	    "accept",
	    function() return _G.docblock_enter() end, -- /** then Enter: the three-line doc block
	    "fallback",
	  },

	  -- Tab / S-Tab wrap around the list instead of stepping off its end onto "nothing selected" (there Enter was a newline, not accept).
	  -- The selection is made right away (blink's own select_next is scheduled): Tab and Enter arriving together, when nvim is busy, would
	  -- otherwise run Enter before the selection exists, and Enter would be a newline. The item is put in the text (auto_insert) one tick
	  -- later: the text cannot be changed while a key mapping runs, and a stale tick (the selection moved on, or Enter accepted) does nothing.
	  ["<Tab>"] = {
	    function(cmp)
	      local l = require("blink.cmp.completion.list")
	      if not (cmp.is_menu_visible() and #l.items > 0) then return end
	      local i = l.selected_item_idx
	      _G.blink_select_idx((i == nil or i >= #l.items) and 1 or i + 1)
	      return true
	    end,
	    "snippet_forward", "fallback",
	  },
	  ["<S-Tab>"] = {
	    function(cmp)
	      local l = require("blink.cmp.completion.list")
	      if not (cmp.is_menu_visible() and #l.items > 0) then return end
	      local i = l.selected_item_idx
	      _G.blink_select_idx((i == nil or i <= 1) and #l.items or i - 1)
	      return true
	    end,
	    "snippet_backward", "fallback",
	  },

	  -- the arrows do not drive the menu: they move the cursor as usual (Tab / S-Tab / C-j do the selecting)
	  ["<Up>"] = false,
	  ["<Down>"] = false,

	  -- shift+enter acts as enter (accepts a selected item, else a newline)
	  ["<S-CR>"] = {
	    "accept",
	    function() vim.api.nvim_feedkeys(vim.keycode("<CR>"), "n", false) return true end,
	  },
	},

      completion = {
        -- the menu shows, but nothing is selected: Enter inserts a newline. The first Tab (or C-j) selects the first item and puts it in
        -- the text right away (auto_insert); Tab again goes to the next one, which replaces it; Enter keeps it
        list = { selection = { preselect = false, auto_insert = true } },
        menu = {
          auto_show = true,
        },
        documentation = {
          auto_show = true,
          auto_show_delay_ms = 200,
          window = {
            border = "rounded",
            direction_priority = {
              menu_north = { "e", "w", "n", "s" },
              menu_south = { "e", "w", "s", "n" },
            },
          },
        },
      },

      -- signature help: "enabled" is what lets C-k (show_signature) work at all; the automatic triggers are off, so it only
      -- appears when asked for (C-k) and hides with C-k again or Alt-q
      signature = {
        enabled = true,
        trigger = { enabled = false },
        window = { border = "rounded", show_documentation = false },
      },

      cmdline = {
        enabled = true,

        -- ":" menu: Tab / S-Tab select, Enter accepts; the arrows go back to history (Up/Down) and cursor moves (Left/Right)
        keymap = {
          preset = "cmdline",
          -- Tab already puts the selected suggestion on the line (auto_insert below, also for "/" and "?" search), so Enter just runs the
          -- line as it is.
          ["<CR>"] = { "fallback" },
          ["<Up>"] = false,
          ["<Down>"] = false,
          ["<Left>"] = false,
          ["<Right>"] = false,
        },

        completion = {
          -- same for ":" : the list shows, nothing is selected until you press Tab, which selects the first item and puts it on the line;
          -- Tab again goes to the next one (S-Tab back), each replacing the last
          list = { selection = { preselect = false, auto_insert = true } },
          menu = {
            auto_show = true,
          },
        },
      },
    },
  },

  -- Mason
  {
    "mason-org/mason.nvim",
    enabled = not vim.g.vscode,

    opts = {},
  },

  -- Mason LSP
  {
    "mason-org/mason-lspconfig.nvim",
    enabled = not vim.g.vscode,

    dependencies = {
      "mason-org/mason.nvim",
      "neovim/nvim-lspconfig",
    },

    opts = {
      ensure_installed = {
        "clangd",
        "ts_ls",
        "pyright",
        "jdtls",
        "rust_analyzer",
        "marksman", -- markdown: links, headings, references, rename
        "dockerls", -- Dockerfile: completion, hover, warnings
        "lua_ls", -- Lua: syntax errors, undefined variables (set up for editing the nvim config below)
        "bashls", -- shell scripts: bash-language-server, which also runs shellcheck (installed on the system) for the diagnostics
        "yamlls", -- YAML, checked against the SchemaStore schema that matches the file name (docker compose, .gitlab-ci.yml, GitHub Actions...)
      },

      automatic_enable = true,
    },
  },

  -- LSP
  {
    "neovim/nvim-lspconfig",
    enabled = not vim.g.vscode,

    dependencies = {
      "saghen/blink.cmp",
      "b0o/schemastore.nvim", -- the SchemaStore catalogue for yamlls (below)
    },

    config = function()
      local capabilities =
        require("blink.cmp").get_lsp_capabilities()

      vim.lsp.config("*", {
        capabilities = capabilities,
      })

      -- tsserver: less background work (same idea as the Emacs config)
      vim.lsp.config("ts_ls", {
        init_options = {
          disableAutomaticTypingAcquisition = true,
          maxTsServerMemory = 3072,
          -- offer symbols from other files / packages (useState, classes, types) and attach their import as an extra edit,
          -- so accepting the item with Enter adds the import line too (no Alt-. needed)
          preferences = {
            includeCompletionsForModuleExports = true,
            includeCompletionsWithInsertText = true,
            includeCompletionsForImportStatements = true,
            allowIncompleteCompletions = true,
          },
        },
      })

      -- lua_ls: knows the nvim API (`vim` is not an "undefined global"), LuaJIT syntax, the runtime files for completion and hover
      vim.lsp.config("lua_ls", {
        -- a project root as usual, else the file's own folder: lua_ls reports nothing for a loose file with no workspace
        root_dir = function(bufnr, on_dir)
          local root = vim.fs.root(bufnr, { ".luarc.json", ".luarc.jsonc", ".stylua.toml", "stylua.toml", "selene.toml", "selene.yml", ".git" })
          on_dir(root or vim.fs.dirname(vim.api.nvim_buf_get_name(bufnr)))
        end,
        settings = {
          Lua = {
            runtime = { version = "LuaJIT" },
            -- the two type-check rules flag valid nvim calls (autocmd event lists, option tables): keep syntax errors, undefined
            -- variables, unused locals and the rest
            diagnostics = { globals = { "vim", "Snacks" }, disable = { "assign-type-mismatch", "param-type-mismatch" } },
            workspace = { checkThirdParty = false, library = { vim.env.VIMRUNTIME } },
            telemetry = { enable = false },
          },
        },
      })

      -- yamlls: schemas from schemastore.nvim (compose files, .gitlab-ci.yml, GitHub workflows, k8s...), chosen by file name.
      -- yamlls' own SchemaStore download is off: the plugin already has the catalogue, offline
      vim.lsp.config("yamlls", {
        settings = {
          yaml = {
            schemaStore = { enable = false, url = "" },
            schemas = require("schemastore").yaml.schemas(),
          },
        },
      })

      -- drop Neovim's default gr* maps so plain `gr` has no timeout delay
      for _, lhs in ipairs({ "grr", "gra", "grn", "gri", "grt", "grx" }) do
        pcall(vim.keymap.del, "n", lhs)
        pcall(vim.keymap.del, "x", lhs)
      end

      vim.api.nvim_create_autocmd("LspAttach", {
        callback = function(event)
          local o = { buffer = event.buf, silent = true }
          local function m(lhs, rhs, desc, mode)
            vim.keymap.set(mode or "n", lhs, rhs, vim.tbl_extend("force", o, { desc = desc }))
          end
          m("gd", vim.lsp.buf.definition, "Go to definition")
          m("gp", "<cmd>Lspsaga peek_definition<cr>", "Peek definition (Lspsaga)")
          m("gD", vim.lsp.buf.declaration, "Go to declaration")
          m("gr", "<cmd>Lspsaga finder ref<cr>", "Show references (Lspsaga)")
          m("gi", vim.lsp.buf.implementation, "Go to implementation")
          m("K", "<cmd>Lspsaga hover_doc<cr>", "Hover docs (Lspsaga)")
          m("<leader>cr", "<cmd>Lspsaga rename<cr>", "Rename symbol (Lspsaga)")
          m("<leader>ca", function() _G.code_action() end, "Code action", { "n", "v" })
          m("<leader>rn", "<cmd>Lspsaga rename<cr>", "Rename symbol (Lspsaga)")
          m("<leader>d", "<cmd>Lspsaga show_line_diagnostics<cr>", "Line diagnostics (Lspsaga)")
        end,
      })

      vim.diagnostic.config({
        virtual_text = true,
        signs = {
          severity = { min = vim.diagnostic.severity.WARN }, -- errors and warnings only
          text = { [vim.diagnostic.severity.ERROR] = "\u{f057}", [vim.diagnostic.severity.WARN] = "\u{f071}" }, -- on the git dashes, where the line has one
          numhl = { -- color the line number instead of using a second sign column
            [vim.diagnostic.severity.ERROR] = "DiagnosticError",
            [vim.diagnostic.severity.WARN] = "DiagnosticWarn",
          },
        },
        underline = true,
        update_in_insert = false,
        severity_sort = true,
      })
    end,
  },

  -- Telescope
  {
    "nvim-telescope/telescope.nvim",
    enabled = not vim.g.vscode,

    dependencies = {
      "nvim-lua/plenary.nvim",
    },

    keys = {
      {
        "<leader>ff",
        "<cmd>Telescope find_files<cr>",
        desc = "Find files",
      },

      {
        "<leader>fg",
        "<cmd>Telescope live_grep<cr>",
        desc = "Find text",
      },

      {
        "<leader>fb",
        "<cmd>Telescope buffers<cr>",
        desc = "Find buffers",
      },

      {
        "<leader>fr",
        "<cmd>Telescope oldfiles<cr>",
        desc = "Recent files",
      },

      {
        "<leader>fh",
        "<cmd>Telescope help_tags<cr>",
        desc = "Help",
      },
    },

    -- one tab per nvim: no "open in new tab" from a picker
    opts = {
      pickers = {
        -- old file versions (githist://<hash>/<path>) are listed as just <hash>/<filename>
        buffers = {
          path_display = function(_, path)
            return _G.githist_label(path) or vim.fn.fnamemodify(path, ":~:.")
          end,
        },
      },
      defaults = {
        -- flex: narrow windows stack the preview above the results instead of dropping it
        layout_strategy = "flex",
        layout_config = { width = 0.95, height = 0.95 },
        path_display = { "truncate" },
        -- C-q still sends Telescope results to the quickfix list.
        mappings = {
          i = {
            ["<C-t>"] = false,
            ["<M-q>"] = "close", -- default is "send to quickfix and open it"; C-q still does that
          },
          n = {
            ["<C-t>"] = false,
            ["<M-q>"] = "close",
          },
        },
      },
    },
  },

  -- Lspsaga: breadcrumbs and focused LSP popups.
  {
    "nvimdev/lspsaga.nvim",
    enabled = not vim.g.vscode,
    lazy = false, -- register symbol tracking before the first LspAttach
    dependencies = { "nvim-tree/nvim-web-devicons" },
    opts = {
      ui = { border = "rounded" },
      symbol_in_winbar = { enable = false }, -- the winbar is lua/saga_breadcrumb.lua: project, path, unsaved dot, git counts, harpoon
      lightbulb = { enable = false }, -- keep git signs and avoid unsolicited action requests
      hover = { max_width = 0.7, max_height = 0.6 },
      rename = { auto_save = false, keys = { quit = "<C-c>" } },
      definition = { keys = { close = "<Esc>" } },
      outline = {
        win_position = "right",
        win_width = 35,
        auto_preview = false, -- off to start with: p in the outline turns the preview on / off
        close_after_jump = false,
        keys = { toggle_or_jump = "<CR>", jump = "o", quit = { "q", "<Esc>" } },
      },
      finder = {
        default = "ref",
        keys = { toggle_or_open = "<CR>", close = "<Esc>" },
      },
      diagnostic = { keys = { quit = { "q", "<Esc>" } } },
    },
    config = function(_, opts)
      require("lspsaga").setup(opts)
      require("saga_breadcrumb").setup()
      -- outline: p toggles the preview of the symbol under the cursor (off by default, auto_preview above). The plugin's own preview is
      -- used: o:preview() starts it, and clearing its CursorMoved autocmd (group "outline") stops it.
      vim.api.nvim_create_autocmd("FileType", {
        pattern = "sagaoutline",
        callback = function(ev)
          vim.keymap.set("n", "p", function()
            local o = require("lspsaga.symbol.outline")
            if vim.b[ev.buf].outline_preview then
              vim.b[ev.buf].outline_preview = false
              pcall(vim.api.nvim_clear_autocmds, { group = "outline", buffer = ev.buf, event = "CursorMoved" })
              if o.preview_winid and vim.api.nvim_win_is_valid(o.preview_winid) then pcall(vim.api.nvim_win_close, o.preview_winid, true) end
              o.preview_winid, o.preview_bufnr = nil, nil
            else
              vim.b[ev.buf].outline_preview = true
              o:preview()
              vim.api.nvim_exec_autocmds("CursorMoved", { group = "outline", buffer = ev.buf }) -- show it for the current line now
            end
          end, { buffer = ev.buf, nowait = true, desc = "Toggle the outline preview" })
        end,
      })
      -- Finder file headers have four-space indentation; reference rows have six.
      vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("SagaFinderFileNavigation", { clear = true }),
        pattern = "sagafinder",
        callback = function(ev)
          local function jump_file(direction)
            local lines = vim.api.nvim_buf_get_lines(ev.buf, 0, -1, false)
            local row = vim.api.nvim_win_get_cursor(0)[1]
            for _ = 1, vim.v.count1 do
              for next_row = row + direction, direction > 0 and #lines or 1, direction do
                if lines[next_row]:match("^    %S") then
                  row = next_row
                  break
                end
              end
            end
            vim.api.nvim_win_set_cursor(0, { row, 0 })
          end
          vim.keymap.set("n", "]f", function() jump_file(1) end,
            { buffer = ev.buf, desc = "Next reference file" })
          vim.keymap.set("n", "[f", function() jump_file(-1) end,
            { buffer = ev.buf, desc = "Previous reference file" })
        end,
      })

    end,
  },

  -- grug-far: project search and replace, live results under one header per file
  {
    "MagicDuck/grug-far.nvim",
    enabled = not vim.g.vscode,
    cmd = "GrugFar",
    opts = {
      headerMaxWidth = 80,
      keymaps = { replace = false }, -- sync only: Replace ignores what's in the results list
    },
    config = function(_, opts)
      -- synced lines get a green check in the sign column (a new search deletes the result lines, which drops their marks). grug-far itself only marks lines you edited in the results, and not at all in
      -- the replace-diff view), so after SPC l / SPC v / SPC s you can see which results are already written to the file.
      -- The wrapper goes in before anything requires the sync action (syncLine, syncFile, syncLocations take it at load).
      vim.api.nvim_set_hl(0, "GrugFarSyncedSign", { fg = "#59e375", bold = true })
      -- Sync changes the open buffer instead of writing the file: you look at the change in the buffer and save with :w (undo with u).
      -- Files that are not open in nvim are still written directly, as grug-far does.
      local current_entry, entry_by_id = nil, {}
      local orig_files = require("grug-far.engine.syncChangedFiles")
      package.loaded["grug-far.engine.syncChangedFiles"] = function(params)
        local rest, errors = {}, ""
        local loaded = {}
        local entry = { bufs = {}, ids = {} } -- what this sync changed, for `u` in the grug-far window
        current_entry = entry
        for _, f in ipairs(params.changedFiles) do
          local b = vim.fn.bufnr(vim.fn.fnamemodify(f.filename, ":p"))
          if b > 0 and vim.api.nvim_buf_is_loaded(b) then loaded[#loaded + 1] = { buf = b, f = f }; entry.bufs[#entry.bufs + 1] = b else rest[#rest + 1] = f end
        end
        for _, l in ipairs(loaded) do
          vim.schedule(function()
            vim.api.nvim_buf_call(l.buf, function()
              for i, c in ipairs(l.f.changedLines) do
                if vim.api.nvim_buf_line_count(l.buf) < c.lnum then
                  errors = errors .. "\nBuffer does not have line " .. c.lnum .. " anymore: " .. l.f.filename
                else
                  if i > 1 then pcall(vim.cmd.undojoin) end -- one `u` undoes the whole sync of this file
                  vim.api.nvim_buf_set_lines(l.buf, c.lnum - 1, c.lnum, false, { c.newLine })
                end
              end
            end)
            params.report_progress(1)
          end)
        end
        if #rest == 0 then
          vim.schedule(function() params.on_finish(#errors > 0 and "error" or "success", errors) end) -- after the progress callbacks above
          return function() end
        end
        local p2 = vim.tbl_extend("force", params, { changedFiles = rest })
        local fin = params.on_finish
        p2.on_finish = function(status, err) fin(status, (err or "") .. errors) end
        return orig_files(p2)
      end
      local sync_ns = vim.api.nvim_create_namespace("grug_far_synced")
      local orig_sync = require("grug-far.actions.sync")
      package.loaded["grug-far.actions.sync"] = function(params)
        local on_success = params.on_success
        local buf, context, r1, r2 = params.buf, params.context, params.startRow, params.endRow
        params.on_success = function()
          if vim.api.nvim_buf_is_valid(buf) then
            -- only the result rows (the ones that carry a file location) in the synced range
            for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, context.locationsNamespace, { r1, 0 }, { r2, -1 }, {})) do
              -- a check at the start of the line (inline text at column 0): the sign column is taken by grug-far's own diff signs, and
              -- text at the end of the line is cut off when the line is long
              local ok, id = pcall(vim.api.nvim_buf_set_extmark, buf, sync_ns, m[2], 0, {
                virt_text = { { "\u{2713} ", "GrugFarSyncedSign" } }, virt_text_pos = "inline", priority = 20,
                invalidate = true, undo_restore = false,
              })
              if ok and current_entry then table.insert(current_entry.ids, id); entry_by_id[id] = current_entry end
            end
          end
          if on_success then on_success() end
        end
        return orig_sync(params)
      end
      -- `u` on a synced result row (the one with the check) undoes that sync in the file buffer, as the file buffer is what changed;
      -- anywhere else in the grug-far window `u` is the normal undo of the inputs
      vim.api.nvim_create_autocmd("FileType", {
        pattern = "grug-far",
        callback = function(ev)
          vim.keymap.set("n", "u", function()
            local row = vim.api.nvim_win_get_cursor(0)[1] - 1
            local marks = vim.api.nvim_buf_get_extmarks(ev.buf, sync_ns, { row, 0 }, { row, -1 }, {})
            local entry = marks[1] and entry_by_id[marks[1][1]]
            if not entry then vim.cmd("normal! " .. vim.v.count1 .. "u") return end
            for _, b in ipairs(entry.bufs) do
              if vim.api.nvim_buf_is_valid(b) then vim.api.nvim_buf_call(b, function() vim.cmd("silent! undo") end) end
            end
            for _, id in ipairs(entry.ids) do pcall(vim.api.nvim_buf_del_extmark, ev.buf, sync_ns, id); entry_by_id[id] = nil end
            vim.notify("grug-far: undid the sync in the file buffer", vim.log.levels.INFO)
          end, { buffer = ev.buf, desc = "Undo the sync of this result (or undo in the inputs)" })
        end,
      })
      require("grug-far").setup(opts)
      -- header shows Help and the sync actions; the other keys still work (g? lists them)
      local help = require("grug-far.render.help")
      local render = help.getHelpVirtLines
      help.getHelpVirtLines = function(context, actions)
        if actions ~= context.actions then return render(context, actions) end -- history window has its own
        return render(context, vim.tbl_filter(function(a)
          return a.text == "Help" or a.text:find("^Sync") ~= nil
        end, actions))
      end
    end,
    keys = {
      { "<leader>sR", function() require("grug-far").open({ transient = true }) end, mode = { "n", "v" }, desc = "Search and replace (grouped by file)" },
      -- same UI, limited to the current file (word under cursor prefilled)
      { "<leader>sr", function()
        require("grug-far").open({ transient = true, prefills = { search = vim.fn.expand("<cword>"), paths = vim.fn.expand("%") } })
      end, desc = "Search and replace in this file" },
    },
  },

  -- Icons
  {
    "nvim-tree/nvim-web-devicons",
    enabled = not vim.g.vscode,
    lazy = true,
  },

  -- Flash
  {
    "folke/flash.nvim",
    event = "VeryLazy",
    opts = {},

    keys = {
      {
        "s",
        mode = { "n", "x", "o" },

        function()
          require("flash").jump()
        end,

        desc = "Flash",
      },

      {
        "S",
        mode = { "n", "x", "o" },

        function()
          require("flash").treesitter()
        end,

        desc = "Flash Treesitter",
      },

      {
        "r",
        mode = "o",

        function()
          require("flash").remote()
        end,

        desc = "Remote Flash",
      },

      {
        "R",
        mode = { "o", "x" },

        function()
          require("flash").treesitter_search()
        end,

        desc = "Treesitter Search",
      },

      {
        "<C-\\>",
        mode = "c",

        function()
          require("flash").toggle()
        end,

        desc = "Toggle Flash Search",
      },
    },
  },

  -- Harpoon: a short per-project list of files to jump between
  {
    "ThePrimeagen/harpoon",
    branch = "harpoon2",
    dependencies = { "nvim-lua/plenary.nvim" },
    keys = (function()
      local function h() return require("harpoon") end
      local keys = {
        { "<leader>ha", function() h():list():add(); vim.cmd.redrawstatus() end, desc = "Harpoon: add file" },
        { "<leader>hd", function() h():list():remove(); vim.cmd.redrawstatus() end, desc = "Harpoon: remove current file" },
        { "<leader>hh", function() h().ui:toggle_quick_menu(h():list()) end, desc = "Harpoon: list" },
      }
      for i = 1, 9 do
        table.insert(keys, { "<leader>h" .. i, function() h():list():select(i) end, desc = "Harpoon: file " .. i })
      end
      return keys
    end)(),
    config = function()
      require("harpoon"):setup()
      -- refresh the statusline when the list is edited in the menu
      require("harpoon"):extend({ LIST_CHANGE = function() vim.cmd.redrawstatus() vim.cmd.redrawtabline() end })
    end,
  },

  -- Buffer manager: the open buffers as an editable list (dd closes one, move a line to reorder, Enter or a line number opens)
  {
    "j-morano/buffer_manager.nvim",
    dependencies = { "nvim-lua/plenary.nvim" },
    opts = { short_file_names = true, show_depth = false }, -- no order_buffers: the list keeps its order (new buffers go to the end), you reorder it by hand
  },

  -- Indent guides: every block has a very dim thin line; the block the cursor is in gets a dashed soft-gray line with a soft-gray underline
  -- on its opening / closing lines. (The six IblL1..6 colours stay: rainbow-delimiters uses them for the brackets.)
  {
    "lukas-reineke/indent-blankline.nvim",
    enabled = not vim.g.vscode,
    main = "ibl",
    config = function()
      local ibl = require("ibl")
      local hooks = require("ibl.hooks")
      local names = { "IblL1", "IblL2", "IblL3", "IblL4", "IblL5", "IblL6" }
      local colors = { "#d98a8a", "#d9b25f", "#7fae6f", "#5fa8b8", "#7d95d6", "#b58ad6" }
      -- One palette for everything, as in the ibl README's rainbow-delimiters section: the brackets (rainbow-delimiters,
      -- see its spec below), the scope guide and the underline on the opening / closing line all take the colour of the
      -- bracket that opens the scope. ibl draws the underline itself as { underline, sp = guide colour }.
      hooks.register(hooks.type.HIGHLIGHT_SETUP, function()
        vim.api.nvim_set_hl(0, "IblIndent", { fg = "#2b2926" }) -- very dim gray (the page is #1b1a1a)
        vim.api.nvim_set_hl(0, "IblScopeGray", { fg = "#968f84" }) -- the current block's dashed line and its underline (ibl derives the underline from this fg)
        for k, name in ipairs(names) do
          vim.api.nvim_set_hl(0, name, { fg = colors[k] })
        end
      end)
      -- ibl only counts functions and statement blocks as scopes by default, so inside `where: { ... }` it
      -- jumped up to the whole method. Add the other bracket pairs, so the innermost { } [ ] ( ) is the scope.
      local brackets = {
        "object", "array", "arguments", "formal_parameters", "class_body", "interface_body", "enum_body",
        "switch_body", "object_pattern", "object_type", "named_imports",
      }
      ibl.setup({
        indent = { char = "│", highlight = "IblIndent" }, -- the other blocks: a thin, very dim gray line (a space or "" would hide them; "" also switches ibl off, scope included)
        -- the scope is the bracket pair / block (treesitter) around the cursor; a list here is picked by its
        -- depth, so level 1 is red, level 2 yellow... as before. Its guide is the thick ▎ in the same tint as
        -- the band on the opening line (the "underline" groups above), so the two read as one shape.
        scope = {
          enabled = true,
          highlight = "IblScopeGray",
          -- dashed vertical line (╎ light double dash; ┆ is the triple-dash one)
          char = "╎",
          show_start = true,
          show_end = true,
          include = { node_type = { typescript = brackets, tsx = brackets, javascript = brackets } },
        },
      })
    end,
  },


  ---------------------------------------------------------------------------
  -- Emacs-parity plugins
  ---------------------------------------------------------------------------
  { -- bufdelete + rename with LSP import updates, and the start screen (just a cat)
    "folke/snacks.nvim",
    lazy = false,
    priority = 900,
    opts = {
      picker = { enabled = true }, -- also replaces vim.ui.select for code actions with a filterable list
      scroll = { enabled = false }, -- no smooth scrolling: the view jumps
      dashboard = {
        enabled = true,
        preset = {
          header = table.concat({
            [[  /\_/\  ]],
            [[ ( o.o ) ]],
            [[  > ^ <  ]],
            [[ /|   |\ ]],
            [[(_|   |_)]],
          }, "\n"),
          keys = {
            {
              icon = "\u{f07b} ",
              key = "p",
              desc = "Open old project",
              action = function()
                -- pick a recent project, cd into it, browse it in Oil
                Snacks.picker.projects({
                  confirm = function(picker, item)
                    picker:close()
                    if not item then return end
                    vim.cmd.cd(vim.fn.fnameescape(item.file))
                    require("oil").open(item.file)
                  end,
                  win = { input = { keys = { ["<c-t>"] = false } } }, -- one tab per nvim
                })
              end,
            },
            { icon = "\u{f07c} ", key = "e", desc = "File explorer", action = function() require("oil").open(vim.fn.getcwd()) end },
            { icon = "\u{f15b} ", key = "n", desc = "Empty buffer", action = ":enew" },
            { icon = "\u{f1e6} ", key = "l", desc = "Update plugins (Lazy, then U)", action = ":Lazy" },
            { icon = "\u{f0ad} ", key = "m", desc = "Mason (LSP servers and tools)", action = ":Mason" },
            { icon = "\u{f0f1} ", key = "h", desc = "Plugin health check", action = ":checkhealth lazy" },
            { icon = "\u{f085} ", key = "s", desc = "LSP health check", action = ":checkhealth vim.lsp" },
            { icon = "\u{f011} ", key = "q", desc = "Exit", action = ":qa" },
          },
        },
        sections = { { section = "header" }, { section = "keys", gap = 1, padding = 1 } },
      },
    },
  },
  {
    "folke/which-key.nvim",
    event = "VeryLazy",
    -- keys that are switched off on purpose (desc "Disabled: ...") are not listed: they only add noise
    opts = { filter = function(mapping) return not (mapping.desc or ""):match("^Disabled") end },
    config = function(_, opts)
      local wk = require("which-key")
      wk.setup(opts)
      wk.add({ { "<C-w>T", hidden = true }, { "<C-w><", hidden = true }, { "<C-w>>", hidden = true }, { "<C-w>+", hidden = true }, { "<C-w>_", hidden = true }, { "<C-w>|", hidden = true }, { "<C-w>s", hidden = true }, { "<C-w>v", hidden = true }, { "<C-w>S", hidden = true } }) -- C-w T (break out into a new tab) is disabled below: one tab per nvim; keep it out of the C-w list
    end,
  },
  { "lewis6991/gitsigns.nvim", event = "VeryLazy", opts = { sign_priority = 5, attach_to_untracked = true, signs = { add = { text = "\u{2507}" }, change = { text = "\u{2507}" }, delete = { text = "\u{2581}" }, topdelete = { text = "\u{2594}" }, changedelete = { text = "\u{2507}" }, untracked = { text = "\u{2507}" } }, signs_staged = { add = { text = "\u{2507}" }, change = { text = "\u{2507}" }, delete = { text = "\u{2581}" }, topdelete = { text = "\u{2594}" }, changedelete = { text = "\u{2507}" } }, current_line_blame_opts = { delay = 250, virt_text_pos = "eol" }, current_line_blame_formatter = function(...) return _G.git_blame_format(...) end } }, -- dashed marks, below the diagnostic icons (priority 10) so an error / warning icon replaces the dash on its line; blame is toggled with SPC t b
  { -- colors conflict blocks (ours / theirs) in the file
    "akinsho/git-conflict.nvim",
    event = "BufReadPost",
    config = function()
      -- the plugin still calls vim.highlight and the table form of vim.validate (both deprecated, upstream has not fixed them):
      -- point vim.highlight at vim.hl and drop its one table-form validate, only while it loads, so no deprecation warning shows
      local validate = vim.validate
      vim.highlight = vim.hl
      vim.validate = function(a, ...) if type(a) == "table" and select("#", ...) == 0 then return end return validate(a, ...) end
      require("git-conflict").setup({ default_mappings = false, disable_diagnostics = false })
      vim.validate = validate
      -- ours = dark green, theirs = dark blue (set after the plugin so ours wins on colorscheme change)
      local function conflict_colors()
        vim.api.nvim_set_hl(0, "GitConflictCurrent", { bg = "#2c4a35" })
        vim.api.nvim_set_hl(0, "GitConflictCurrentLabel", { bg = "#3f7a52", bold = true })
        vim.api.nvim_set_hl(0, "GitConflictIncoming", { bg = "#24454d" })
        vim.api.nvim_set_hl(0, "GitConflictIncomingLabel", { bg = "#2f7a88", bold = true })
        vim.api.nvim_set_hl(0, "GitConflictAncestor", { bg = "#2f2c29" })
        vim.api.nvim_set_hl(0, "GitConflictAncestorLabel", { bg = "#525053", bold = true })
      end
      conflict_colors()
      vim.api.nvim_create_autocmd("ColorScheme", { callback = conflict_colors })
    end,
  },
  { -- git graph buffer, see SPC g l. Enter on a commit opens it in Diffview; Enter in visual mode diffs the range.
    "isakbm/gitgraph.nvim",
    lazy = true,
    opts = {
      format = { timestamp = "%Y-%m-%d %H:%M", fields = { "hash", "timestamp", "author", "branch_name", "tag" } },
      hooks = {
        on_select_commit = function(c) vim.cmd("DiffviewOpen " .. c.hash .. "^!") end,
        on_select_range_commit = function(from, to) vim.cmd("DiffviewOpen " .. from.hash .. "~1.." .. to.hash) end,
      },
    },
  },
  { -- 3-way merge tool: ours | merged (edit here) | theirs
    "sindrets/diffview.nvim",
    cmd = { "DiffviewOpen", "DiffviewClose", "DiffviewFileHistory" },
    dependencies = { "nvim-lua/plenary.nvim" },
    config = function()
      local function merge_colors()
        local hl = vim.api.nvim_set_hl
        hl(0, "MergeOurs", { bg = "#2c4a35" })
        hl(0, "MergeOursText", { bg = "#3f7a52" })
        hl(0, "MergeTheirs", { bg = "#24454d" })
        hl(0, "MergeTheirsText", { bg = "#2f7a88" })
        -- middle window: no diff background, so only the conflict colors show there
        hl(0, "MergeLocal", { bg = "NONE" })
        hl(0, "MergeLocalText", { bg = "NONE" })
        hl(0, "MergeFiller", { fg = "#525053", bg = "#1b1a1a" })
      end
      merge_colors()
      vim.api.nvim_create_autocmd("ColorScheme", { callback = merge_colors })
      -- diff3_horizontal: a = ours (left), b = merged file (middle), c = theirs (right)
      local winhl = {
        a = "DiffAdd:MergeOurs,DiffChange:MergeOurs,DiffText:MergeOursText,DiffDelete:MergeFiller",
        b = "DiffAdd:MergeLocal,DiffChange:MergeLocal,DiffText:MergeLocalText,DiffDelete:MergeFiller",
        c = "DiffAdd:MergeTheirs,DiffChange:MergeTheirs,DiffText:MergeTheirsText,DiffDelete:MergeFiller",
      }
      require("diffview").setup({
        view = { merge_tool = { layout = "diff3_horizontal", disable_diagnostics = true } },
        hooks = {
          diff_buf_win_enter = function(_, winid, ctx)
            if winhl[ctx.symbol] and ctx.layout_name:match("^diff3") then
              vim.wo[winid].winhighlight = winhl[ctx.symbol]
            end
          end,
        },
      })
    end,
  },
  {
    "HiPhish/rainbow-delimiters.nvim",
    event = "BufReadPost",
    -- tsx: its default query paints JSX tag names and < > in the bracket-depth colours; "rainbow-parens"
    -- keeps the rainbow on ( ) [ ] { } only, so tag names get Alabaster's blue instead
    init = function()
      -- same six groups as the indent guides (IblL1..6, defined in the ibl spec), so a bracket and its scope match
      vim.g.rainbow_delimiters = {
        query = { tsx = "rainbow-parens" },
        highlight = { "IblL1", "IblL2", "IblL3", "IblL4", "IblL5", "IblL6" },
      }
    end,
  },
  { "nvim-treesitter/nvim-treesitter-context", event = "BufReadPost", opts = {
    max_lines = 3,
    -- no sticky header in the SPC o m markdown preview: its float copies buffer lines and render-markdown's virtual table rows come
    -- along, so pieces of tables show in the wrong place. markdown_view_toggle re-runs enable() so this is checked again.
    on_attach = function(buf) return not vim.b[buf].markdown_view end,
  } },
  {
    "catgoose/nvim-colorizer.lua", -- #rrggbb / #rrggbbaa text gets its own colour as background (names like "red" and tailwind are off: they hit plain code)
    event = "VeryLazy",
    opts = {
      options = {
        parsers = {
          names = { enable = false },
          tailwind = { enable = false },
          hex = { default = false, rrggbb = true, rrggbbaa = true },
        },
        display = { mode = "background" },
      },
    },
  },
  {
    "kylechui/nvim-surround",
    event = "VeryLazy",
    init = function()
      vim.g.nvim_surround_no_visual_mappings = true -- `S` in visual is flash treesitter
    end,
    config = function()
      -- ( { [ < wrap without the inner spaces (nvim-surround's default pads them: "( text )"); the closing forms, b B r > and the quotes were already tight
      require("nvim-surround").setup({
        surrounds = {
          ["("] = { add = { "(", ")" } },
          ["{"] = { add = { "{", "}" } },
          ["["] = { add = { "[", "]" } },
          ["<"] = { add = { "<", ">" } },
        },
      })
      vim.keymap.set("x", "gs", "<Plug>(nvim-surround-visual)", { desc = "Surround selection" })
      -- ysw = ysiw, ysW = ysiW (the plain "w" motion only wrapped from the cursor to the next word, rarely wanted)
      vim.keymap.set("n", "ysw", "ysiw", { remap = true, desc = "Surround word" })
      vim.keymap.set("n", "ysW", "ysiW", { remap = true, desc = "Surround WORD" })
      -- same idea for paragraphs and brackets: ysp = ysip, ys( = ysi(, ys{ = ysi{, ys[ = ysi[, ys< = ysi<
      -- (yst is NOT remapped: "t{char}" is a motion, ysta, would stop working)
      for _, k in ipairs({ "p", "(", "{", "[", "<" }) do
        vim.keymap.set("n", "ys" .. k, "ysi" .. k, { remap = true, desc = "Surround inside " .. k })
      end
    end,
  },
  {
    "mbbill/undotree",
    cmd = "UndotreeToggle",
    init = function() vim.g.undotree_SetFocusWhenToggle = 1 end, -- SPC s u moves the cursor into the tree
  },
  { -- ":" as a floating popup (upper middle). Only the command line: messages, notify and LSP UI stay as they were
    "folke/noice.nvim",
    event = "VeryLazy",
    dependencies = { "MunifTanjim/nui.nvim" },
    opts = {
      cmdline = { enabled = true, view = "cmdline_popup" },
      -- every message ("written", errors, warnings, echo) is a toast through nvim-notify; the search count (lualine has it), the
      -- recording notice (lualine has it) and the pending keys (lualine has them) are not shown a second time
      messages = { enabled = true, view = "notify", view_error = "notify", view_warn = "notify", view_history = "messages", view_search = false },
      routes = {
        -- plain messages ("written", "N substitutions", "N lines yanked" ...): without noice's replace / merge options these are shown
        { filter = { event = "msg_show", kind = { "", "list_cmd" } }, view = "notify" },
        -- saving sends two messages, the bare file name and then the "written" line: only the second one is shown
        { filter = { event = "msg_show", kind = "bufwrite", find = "written" }, view = "notify" },
        { filter = { event = "msg_show", kind = "bufwrite" }, opts = { skip = true } },
        { filter = { event = "msg_show", kind = { "empty", "search_cmd" } }, opts = { skip = true } }, -- clear-the-line and the echoed /pattern
        { filter = { event = "msg_show", kind = { "undo", "quickfix", "shell_out", "shell_err", "shell_cmd" } }, view = "notify" },
        { filter = { event = "msg_showmode" }, opts = { skip = true } },
        { filter = { event = "msg_showcmd" }, opts = { skip = true } },
        { filter = { event = "msg_show", kind = "search_count" }, opts = { skip = true } },
      },
      popupmenu = { enabled = false },
      notify = { enabled = false },
      lsp = {
        progress = { enabled = false },
        hover = { enabled = false },
        signature = { enabled = false },
        message = { enabled = false },
      },
      views = {
        cmdline_popup = {
          position = { row = "20%", col = "50%" }, -- percentages centre the popup on that point of the screen
          size = { width = "60%", height = 1 },
          border = { style = "rounded", padding = { 0, 1 } },
        },
      },
    },
  },
  {
    "rcarriga/nvim-notify",
    event = "VeryLazy",
    config = function()
      local notify = require("notify")
      -- Notifications stack upward from the bottom-right corner.
      notify.setup({ timeout = 3000, render = "compact", stages = require("notify.stages.fade")(require("notify.stages.util").DIRECTION.BOTTOM_UP), background_colour = "#2f2c29" })
      vim.notify = notify -- every vim.notify call in this config (and plugins) goes through it
      -- tender colours on a dark grey background
      local function colours()
        local lvl = { ERROR = "#fc618d", WARN = "#fce566", INFO = "#5ad4e6", DEBUG = "#8b888f", TRACE = "#bab6c0" }
        for name, fg in pairs(lvl) do
          for _, part in ipairs({ "Border", "Icon", "Title" }) do
            vim.api.nvim_set_hl(0, "Notify" .. name .. part, { fg = fg })
          end
          vim.api.nvim_set_hl(0, "Notify" .. name .. "Body", { fg = "#d4cec4", bg = "#2f2c29" })
        end
        vim.api.nvim_set_hl(0, "NotifyBackground", { bg = "#2f2c29" })
      end
      colours()
      vim.api.nvim_create_autocmd("ColorScheme", { callback = colours })
    end,
  },
  {
    -- statusline + tabline (encoding > path > git counts ... harpoon slots); no winbar section, Lspsaga owns that.
    -- Same content as the old hand-written statusline (project, branch, name, flags, diagnostics | macro, search, lang, position), lualine styling
    "nvim-lualine/lualine.nvim",
    event = "VeryLazy",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    config = function()
      -- Flat "evil in-between" style (same as the tmux status bar): one background, no blocks, only coloured text. The mode shows as
      -- the mode word and a ▊ at the left end, both in the mode colour (mode_fg below); the position on the right takes it too.
      local theme = require("lualine.themes.auto")
      local bg_c = "#100f0e"
      -- mode colours. As blocks (dark text on the colour) they stay in use for the project block of the winbar (lua/saga_breadcrumb.lua)
      -- and the incline bar (lua/incline_bar.lua), through _G.mode_a
      local mode_a = {
        normal = { fg = "#1b1a1a", bg = "#8fabc4", gui = "bold" },
        insert = { fg = "#1b1a1a", bg = "#86bd80", gui = "bold" },
        visual = { fg = "#1b1a1a", bg = "#e0d48e", gui = "bold" },
        replace = { fg = "#1b1a1a", bg = "#d98578", gui = "bold" },
        command = { fg = "#1b1a1a", bg = "#e6d6ba", gui = "bold" },
      }
      for m, a in pairs(mode_a) do
        theme[m].a = { fg = a.bg, bg = bg_c, gui = "bold" }
        theme[m].b = { fg = "#999187", bg = bg_c }
        theme[m].c = { fg = "#d4cec4", bg = bg_c }
        theme[m].x = { fg = "#d4cec4", bg = bg_c }
        theme[m].y = { fg = "#d4cec4", bg = bg_c }
        theme[m].z = { fg = a.bg, bg = bg_c, gui = "bold" }
      end
      theme.inactive = {
        a = { fg = "#b8b1a6", bg = bg_c },
        b = { fg = "#999187", bg = bg_c },
        c = { fg = "#625b53", bg = bg_c },
      }
      _G.mode_a = {}
      for m, a in pairs(mode_a) do _G.mode_a[m] = a end
      -- the colour of the current state: macro recording red, markdown preview violet, resize mode peach, else the vim mode's colour
      local function mode_fg()
        if vim.fn.reg_recording() ~= "" then return "#d9344f" end
        if vim.b.markdown_view then return "#b58ad6" end
        if vim.g.resize_mode then return "#eab06e" end
        local m = vim.fn.mode():sub(1, 1)
        local key = ({ i = "insert", v = "visual", V = "visual", ["\22"] = "visual", s = "visual", S = "visual", R = "replace", c = "command" })[m] or "normal"
        return mode_a[key].bg
      end
      local function in_mode(bold) return function() return { fg = mode_fg(), bg = bg_c, gui = bold and "bold" or nil } end end
      -- the line number of the cursor line in the gutter takes the same colour as the mode (and the macro / preview / resize colours)
      local function sync_cursor_nr() vim.api.nvim_set_hl(0, "CursorLineNr", { fg = mode_fg(), bold = true }) end
      sync_cursor_nr()
      vim.api.nvim_create_autocmd({ "ModeChanged", "RecordingEnter", "RecordingLeave", "ColorScheme", "BufEnter", "WinEnter" }, {
        callback = function() vim.schedule(sync_cursor_nr) end, -- scheduled: reg_recording() is only set once the event is done
      })
      local edge = { function() return "\u{258a}" end, padding = 0, color = in_mode(false) } -- ▊
      -- "#rrggbb" foreground of a highlight group (lualine wants a hex string, not the number nvim returns)
      _G.hl_hex = function(name)
        local fg = vim.api.nvim_get_hl(0, { name = name, link = false }).fg
        return fg and string.format("#%06x", fg) or "#8b888f"
      end
      require("lualine").setup({
        options = {
          theme = theme,
          globalstatus = true, -- one statusline at the bottom, for the focused window (Lspsaga shows symbol breadcrumbs at the top)
          component_separators = { left = "", right = "" }, -- flat: no separators at all
          section_separators = { left = "", right = "" },
        },
        sections = {
          lualine_a = {
            edge,
            {
              -- one icon + one letter (3 cells, like the old NOR / INS): the icon is the mode family, the letter vim's own (v / V / B for
              -- the visual kinds). The space after the icon is needed: Iosevka Nerd Font draws icons wider than one cell.
              -- (the project name is in the winbar); Z while C-w r (resize) is on, P in the markdown preview
              "mode",
              fmt = function(name)
                if vim.b.markdown_view then return "\u{f48a} P" end -- markdown
                if vim.g.resize_mode then return "\u{f0a68} Z" end -- resize arrows
                local rec = vim.fn.reg_recording()
                if rec ~= "" then return "\u{f111} " .. rec end -- recording a macro: red dot + register (the colour is red)
                local vim_i, pen, sel, rep, cmd, term = "\u{e62b}", "\u{f040}", "\u{f0485}", "\u{f06d4}", "\u{f120}", "\u{f489}"
                local short = ({
                  NORMAL = vim_i .. " N", ["O-PENDING"] = vim_i .. " N",
                  VISUAL = sel .. " v", ["V-LINE"] = sel .. " V", ["V-BLOCK"] = sel .. " B",
                  SELECT = sel .. " s", ["S-LINE"] = sel .. " S", ["S-BLOCK"] = sel .. " S",
                  INSERT = pen .. " I", REPLACE = rep .. " R", ["V-REPLACE"] = rep .. " R",
                  COMMAND = cmd .. " C", EX = cmd .. " C", MORE = cmd .. " M", CONFIRM = cmd .. " ?", SHELL = term .. " T", TERMINAL = term .. " T",
                })[name] or name
                return short
              end,
              color = in_mode(true),
              padding = { left = 1, right = 1 },
            },
          },
          lualine_b = {
            {
              "branch",
              icon = "\u{f418}",
              -- a long branch (JIRA-1234-some-long-title) is cut to 18 characters from the start, the rest becomes …
              fmt = function(name)
                local max = 18
                if vim.fn.strchars(name) > max then return vim.fn.strcharpart(name, 0, max - 1) .. "\u{2026}" end
                return name
              end,
              padding = { left = 1, right = 1 },
            },
          },
          lualine_c = {
            -- the full path of the current file, plain text (terminal / help / quickfix: their name; Oil: the folder)
            { function()
              local name = vim.api.nvim_buf_get_name(0)
              if _G.githist_label(name) then return _G.githist_label(name) end
              if vim.bo.filetype == "oil" then return (name:gsub("^oil://", "")) end
              if vim.bo.buftype ~= "" then return vim.fn.expand("%:t") end
              -- long path: keep the start (~/Tuan) and the end (folder/file), the middle becomes "..." (three dots, not the … glyph: in Iosevka it is drawn wider than its cell and crowds the next /)
              local path = vim.fn.fnamemodify(name, ":p:~")
              local budget = math.max(30, vim.o.columns - 70) -- room left beside branch / mode / the centred lsp / right items
              if vim.fn.strchars(path) <= budget then return path end
              local segs = vim.split(path, "/", { plain = true })
              local nhead = segs[1] == "" and 3 or 2 -- "/usr/lib" or "~/Tuan"
              if #segs <= nhead + 1 then return path end
              local head = table.concat(vim.list_slice(segs, 1, nhead), "/")
              local tail = segs[#segs]
              for i = #segs - 1, nhead + 1, -1 do
                local try = segs[i] .. "/" .. tail
                if vim.fn.strchars(head .. "/.../" .. try) > budget then break end
                tail = try
              end
              return head .. "/.../" .. tail
            end,
            -- yellow while unsaved, like the file name in the incline bar
            color = function() return { fg = vim.bo.modified and "#e0d48e" or "#ddd7cc" } end, padding = { left = 1, right = 0 } },
            { function() return vim.trim(_G.flags_status()) end, color = { fg = "#d29a5c", gui = "bold" } }, -- [+] [RO] ...
          },
          -- right side: resize hint / search count, the language servers and their state right before the indent (click it to change), then line:col
          -- in the mode colour (no ▊ on this end)
          lualine_x = {
            { function() return vim.g.resize_mode and "h j k l resize   = equal   Esc done" or "" end },
            { "searchcount", maxcount = 999, timeout = 100 },
            { function() return require("lsp_state").status() end, color = function() return require("lsp_state").color() end }, -- server names and state (lua/lsp_state.lua)
            { function() return _G.indent_label() end, on_click = function() _G.indent_choose() end, color = { fg = "#999187" } },
            -- line:column only (no percentage / Top / Bot): 372:7
            {
              function() return string.format("%d:%d", vim.fn.line("."), vim.fn.col(".")) end,
              color = in_mode(true),
            },
          },
          lualine_y = {}, -- lualine fills these with progress / location unless they are set empty: everything is in x
          lualine_z = {},
        },
        inactive_sections = { lualine_c = { "filename" }, lualine_x = { "location" } },
      })
    end,
  },
  { -- ( { [ close themselves: typing the opening one inserts the pair with the cursor between; typing the closing one steps over it,
    -- Backspace on an empty pair removes both, and Enter between { } opens an indented line. Double quotes pair too; single quotes and backticks do not.
    "windwp/nvim-autopairs",
    event = "InsertEnter",
    config = function()
      local npairs = require("nvim-autopairs")
      npairs.setup({ check_ts = true }) -- treesitter: no pair inside a string or comment where it would be wrong
      for _, q in ipairs({ "'", "`" }) do npairs.remove_rule(q) end -- only " pairs: ' is an apostrophe in prose, ` stays manual
    end,
  },
  { -- JSX / HTML: typing <div> adds </div>, typing </ completes the closing tag, renaming an opening tag renames its closing tag
    "windwp/nvim-ts-autotag",
    event = "InsertEnter",
    opts = {
      opts = { enable_close = true, enable_rename = true, enable_close_on_slash = true },
      -- not in markdown (the plugin treats it as html by default): <exact_public_ip> in a sentence must stay as typed
      per_filetype = { markdown = { enable_close = false, enable_rename = false, enable_close_on_slash = false } },
    },
  },
  {
    "stevearc/conform.nvim",
    cmd = "ConformInfo",
    opts = { formatters_by_ft = { python = { "black" }, rust = { "rustfmt" } } },
  },
  { -- the bar at the top right of every window (replaces the winbar): lua/incline_bar.lua
    "b0o/incline.nvim",
    event = "VeryLazy",
    config = function() require("incline_bar").setup() end,
  },
  { -- markdown rendered in the buffer itself (headings, tables, code blocks, checkboxes ...); SPC o m toggles it, off by default
    "MeanderingProgrammer/render-markdown.nvim",
    ft = "markdown",
    dependencies = { "nvim-treesitter/nvim-treesitter", "nvim-tree/nvim-web-devicons" },
    opts = {
      enabled = false,
      render_modes = true, -- rendered in every mode, also while selecting (the default is only normal / command / terminal)
      anti_conceal = { enabled = false }, -- the line under the cursor looks like all the others (this is a view mode, not an editor)
      win_options = { concealcursor = { rendered = "nvic" } }, -- the cursor line keeps its concealed marks too
    },
    config = function(_, opts)
      require("render-markdown").setup(opts)
      -- A table row too wide for the window is drawn as wrapped virtual lines over the hidden real line, and the plugin always shows the
      -- raw line under the cursor (it needs editable cells; no option turns that off, core/ui.lua Updater:hide). The SPC o m preview is
      -- read-only, so there the wrapped row stays drawn under the cursor too. Outside the preview the plugin behaves as before.
      local updater = require("render-markdown.core.ui").updater
      local hide = updater.hide
      updater.hide = function(self, extmark, range)
        if extmark:get().replace and vim.b[self.buf].markdown_view then return false end
        return hide(self, extmark, range)
      end
    end,
  },
  { -- multiple cursors, live in insert mode (the typing shows at every cursor as you type). Replaces multicursor.nvim below.
    "mg979/vim-visual-multi",
    branch = "master",
    init = function()
      -- multiple cursors start from Ctrl-d (the word, again for the next match) or Ctrl-Shift-Down / Up (add a cursor below the bottom-most /
      -- above the top-most one, so the set grows both ways); then c / i / a ... act at every cursor.
      -- VM's other start-up keys (Ctrl-Up/Down, Shift-arrows, Ctrl-n, backslash chords...) are off: they kept firing by accident.
      -- Once VM is running its own keys (n N q Q Tab, Esc to leave) still work.
      -- VM maps [ and ] (go to previous / next cursor), which clash with maps in this config: they live on Alt-N / Alt-n.
      vim.g.VM_default_mappings = 0
      vim.g.VM_mouse_mappings = 0
      vim.g.VM_maps = {
        ["Find Under"] = "<C-d>",
        ["Find Subword Under"] = "<C-d>",
        ["Goto Next"] = "<M-n>",
        ["Goto Prev"] = "<M-N>",
      }
      vim.g.VM_show_warnings = 0
      vim.g.VM_set_statusline = 0 -- VM info goes to the winbar instead (lua/saga_breadcrumb.lua); the statusline stays lualine
      vim.cmd([[
        function! VMAddAtEdge(dir) abort
          if exists('b:VM_Selection') && !empty(b:VM_Selection) && has_key(b:VM_Selection, 'Regions')
            let n = len(b:VM_Selection.Regions)
            if n > 0
              call b:VM_Selection.Global.select_region(a:dir > 0 ? n - 1 : 0)
            endif
          endif
          if a:dir > 0
            call vm#commands#add_cursor_down(0, 1)
          else
            call vm#commands#add_cursor_up(0, 1)
          endif
        endfunction
        nnoremap <silent> <C-S-Down> :<C-u>call VMAddAtEdge(1)<CR>
        nnoremap <silent> <C-S-Up> :<C-u>call VMAddAtEdge(-1)<CR>
      ]])
    end,
    config = function()
      -- Ctrl-d: the first press only selects the word under the cursor (visual mode); the second press (in visual mode) is VM's own
      -- Ctrl-d: it starts the multiple cursors from that selection, further presses add the next match.
      vim.keymap.set("n", "<C-d>", "viw", { desc = "Select word under cursor" })
    end,
  },
  {
    "jake-stewart/multicursor.nvim",
    enabled = false, -- replaced by vim-visual-multi (live insert); the config is kept in case we go back
    branch = "1.0",
    event = "VeryLazy",
    config = function()
      local mc = require("multicursor-nvim")
      mc.setup()
      -- ctrl+shift+down / up: add a cursor, like VS Code. Down adds one below the bottom-most cursor, up above the top-most one, so
      -- the set keeps growing both ways (the plugin's own lineAddCursor works from the main cursor, which is the last one
      -- added, so "up" after "down" went nowhere). Then i / a / A / c... act at every cursor.
      local function at_edge(direction, fn)
        mc.action(function(ctx)
          local edge = direction == 1 and ctx:lastCursor() or ctx:firstCursor()
          if edge then edge:select() end
        end)
        fn(direction)
      end
      local function add_cursor(direction) at_edge(direction, mc.lineAddCursor) end
      local function skip_cursor(direction) at_edge(direction, mc.lineSkipCursor) end
      vim.keymap.set({ "n", "x" }, "<C-S-Down>", function() add_cursor(1) end, { desc = "Add cursor below the last one" })
      vim.keymap.set({ "n", "x" }, "<C-S-Up>", function() add_cursor(-1) end, { desc = "Add cursor above the first one" })
      -- Alt-d or SPC m c: cursor mode. While it is on, j / k add a cursor on the line below / above, and J / K move down / up without
      -- adding one (skip a line). Any other key ends the mode and does its normal job, so after the last j just press c, A, i... to
      -- edit at every cursor; SPC m c again ends it quietly; Esc ends it and clears the cursors (the plugin's own Esc).
      -- The mode is a set of buffer-local maps (they win over your global j / k), removed when it ends.
      local mode = { on = false, buf = nil, ns = vim.api.nvim_create_namespace("cursor_mode") }
      local mode_keys = { j = true, k = true, J = true, K = true }
      local function leave_mode()
        if not mode.on then return end
        mode.on = false
        vim.on_key(nil, mode.ns)
        for _, k in ipairs({ "j", "k", "J", "K" }) do pcall(vim.keymap.del, { "n", "x" }, k, { buffer = mode.buf }) end
        vim.api.nvim_echo({ { "" } }, false, {})
      end
      local function toggle_cursor_mode()
        if mode.on then return leave_mode() end
        mode.on, mode.buf = true, vim.api.nvim_get_current_buf()
        local o = { buffer = mode.buf, nowait = true, silent = true }
        local function m(k, fn) vim.keymap.set({ "n", "x" }, k, fn, o) end
        m("j", function() add_cursor(1) end)
        m("k", function() add_cursor(-1) end)
        m("J", function() skip_cursor(1) end)
        m("K", function() skip_cursor(-1) end)
        vim.on_key(function(_, typed)
          if typed ~= "" and not mode_keys[typed] then leave_mode() end
        end, mode.ns)
        vim.api.nvim_echo({ { "-- CURSORS --  j/k add   J/K skip   any other key ends", "ModeMsg" } }, false, {})
      end
      vim.keymap.set("n", "<leader>mc", toggle_cursor_mode, { desc = "Cursor mode (j/k add cursors)" })
      vim.keymap.set("n", "<M-d>", toggle_cursor_mode, { desc = "Cursor mode (j/k add cursors)" }) -- alt+d pairs with ctrl+d (select word / next match)
      -- like VS Code: first press only selects the word under the cursor, then each press adds the next match
      vim.keymap.set("n", "<C-d>", "viw", { desc = "Select word under cursor" })
      vim.keymap.set("x", "<C-d>", function() mc.matchAddCursor(1) end, { desc = "Add next match cursor" })
      mc.addKeymapLayer(function(layerSet)
        layerSet({ "n", "x" }, "<esc>", function()
          if not mc.cursorsEnabled() then mc.enableCursors() else mc.clearCursors() end
        end)
      end)
    end,
  },
  -- Oil
  {
    "stevearc/oil.nvim",
    enabled = not vim.g.vscode,
    lazy = false, -- load at startup so `nvim .` / `:e .` open Oil instead of netrw

    dependencies = {
      "nvim-tree/nvim-web-devicons",
    },

    -- top row of every Oil window: the full path of the folder it shows (read-only; Lspsaga skips Oil buffers).
    -- Evaluated per window (statusline_winid), so splits each show their own folder. %< cuts a too-long path from its left.
    init = function()
      function _G.oil_winbar() -- project block (mode coloured) and the folder, built in lua/saga_breadcrumb.lua
        return require("saga_breadcrumb").oil_bar(vim.g.statusline_winid)
      end
    end,

    keys = {
      {
        "<leader>e",
        "<cmd>Oil<cr>",
        desc = "File browser",
      },
    },

    opts = {
      default_file_explorer = true,
      delete_to_trash = true, -- restore: g\ shows the trash, dd the file, go to the folder, p, :w

      -- one tab per nvim: no "open in new tab", no tab-local :tcd
      keymaps = {
        ["<C-t>"] = false,
        ["g~"] = false,
        -- Alt-Enter: like Enter on a folder, but keeps going down while the folder holds exactly one entry and that
        -- entry is a folder (Java packages: com/application/app). Stops at the first folder with a file, several
        -- entries, or a symlink. Hidden entries count. On a file it is the same as Enter.
        ["<M-CR>"] = {
          desc = "Open folder, descending through single-child folders",
          mode = "n",
          callback = function()
            local oil = require("oil")
            local entry, dir = oil.get_cursor_entry(), oil.get_current_dir()
            if not entry or not dir or entry.type ~= "directory" then return require("oil.actions").select.callback() end
            local path = vim.fs.joinpath(dir, entry.name)
            for _ = 1, 64 do -- bounded, in case of odd trees
              local handle = vim.uv.fs_scandir(path)
              if not handle then break end
              local first, count = nil, 0
              while true do
                local name, kind = vim.uv.fs_scandir_next(handle)
                if not name then break end
                count = count + 1
                if count == 1 then first = { name = name, kind = kind } end
                if count > 1 then break end
              end
              if count ~= 1 or first.kind ~= "directory" then break end
              path = vim.fs.joinpath(path, first.name)
            end
            oil.open(path)
          end,
        },
      },

      lsp_file_methods = { enabled = false }, -- imports are updated by the OilActionsPre hook near the end of this file

      view_options = {
        show_hidden = true,
      },
    },
  },
})

-------------------------------------------------------------------------------
-- Keymaps (ported from the Doom Emacs config, see emacs_config/KEY_GUIDE.md)
-------------------------------------------------------------------------------
local map = vim.keymap.set
local function tb(fn, opts)
  return function() require("telescope.builtin")[fn](opts) end
end

-- ctrl+s save, ctrl+f search in buffer, esc clears highlight
map({ "n", "v" }, "<C-s>", "<cmd>write<cr>", { desc = "Save" })
map("i", "<C-s>", "<cmd>write<cr><esc>", { desc = "Save and back to normal mode" })
map("i", "<C-z>", "<C-o>u", { desc = "Undo (insert mode)" })
map({ "n", "v" }, "<S-CR>", "<CR>", { remap = true, desc = "Same as Enter" })
map({ "n", "v" }, "<C-f>", "/", { desc = "Search in buffer" })
map("n", "<Esc>", "<cmd>nohlsearch<bar>redrawstatus<cr>", { desc = "Clear highlight" })

-- IDE-style selection: shift+arrows/home/end start a selection, typing replaces it,
-- plain movement drops it. ctrl+shift+arrow = shift+arrow (vim's <S-Left>/<S-Right> already move by word).
vim.opt.keymodel = "startsel,stopsel"
vim.opt.selectmode = "key"
for key, w in pairs({ ["<C-S-Left>"] = "b", ["<C-S-Right>"] = "w" }) do
  map("i", key, "<C-o>v" .. w .. "<C-g>", { desc = "Select word" })
  map("n", key, "v" .. w .. "<C-g>", { desc = "Select word" })
  map("x", key, w, { desc = "Select word" })
  map("s", key, "<C-o>" .. w, { desc = "Select word" })
end

-- alt+p / alt+o: indent / outdent
map("n", "<M-p>", ">>", { desc = "Indent" })
map("n", "<M-o>", "<<", { desc = "Outdent" })
map("i", "<M-p>", "<C-t>", { desc = "Indent" })
map("i", "<M-o>", "<C-d>", { desc = "Outdent" })
map("v", "<M-p>", ">gv", { desc = "Indent" })
map("v", "<M-o>", "<gv", { desc = "Outdent" })

-- ctrl+n toggles Oil: opens at the current file's folder, again goes back to where you were
map({ "n", "v" }, "<C-n>", function()
  if vim.bo.filetype ~= "oil" then return require("oil").open() end
  if vim.bo.modified then return vim.notify("Oil has unsaved changes: :w to apply, u to undo", vim.log.levels.WARN) end
  require("oil").close()
end, { desc = "Toggle Oil" })
map({ "n", "v" }, "<C-b>", function() require("buffer_menu").toggle() end, { desc = "Switch buffer" })

-- scroll: <C-d>/<C-f>/<C-b> are taken above, so the native scrolls live on other keys
-- (normal! ignores mappings, so it reaches the built-in <C-d>/<C-u>).
-- Alt-j / Alt-k scroll half a page
map({ "n", "x" }, "<M-j>", [[<Cmd>exe "normal! \<C-d>"<CR>]], { desc = "Half page down" })
map({ "n", "x" }, "<M-k>", [[<Cmd>exe "normal! \<C-u>"<CR>]], { desc = "Half page up" })
-- <PageDown>/<PageUp> are already full-page scroll natively

-- diagnostics / hunks: ]d [d ]g [g
map("n", "]d", function() vim.diagnostic.jump({ count = vim.v.count1, float = false }) end, { desc = "Next diagnostic (no popup)" })
map("n", "[d", function() vim.diagnostic.jump({ count = -vim.v.count1, float = false }) end, { desc = "Prev diagnostic (no popup)" })
map("n", "]g", function() require("gitsigns").nav_hunk("next") end, { desc = "Next hunk" })
map("n", "[g", function() require("gitsigns").nav_hunk("prev") end, { desc = "Prev hunk" })

-- ctrl+alt+arrows: focus window
for key, dir in pairs({ Left = "h", Down = "j", Up = "k", Right = "l" }) do
  map("n", "<C-M-" .. key .. ">", "<C-w>" .. dir, { desc = "Focus window " .. dir })
end

-- ctrl+w q: number every window (big digit in its middle, like tmux's Alt-e q), press the number to jump there; anything else
-- cancels. Windows are numbered left to right, top to bottom. Up to 9 windows.
-- tender blue (the normal-mode block of the statusline) with dark text; re-applied after a colour scheme change, which clears custom groups
local function window_number_colors() vim.api.nvim_set_hl(0, "WindowNumber", { fg = "#1b1a1a", bg = "#8fabc4", bold = true }) end
window_number_colors()
vim.api.nvim_create_autocmd("ColorScheme", { callback = function() vim.schedule(window_number_colors) end })
local function numbered_wins()
  local wins = {}
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_config(w).relative == "" then wins[#wins + 1] = w end
  end
  table.sort(wins, function(a, b)
    local pa, pb = vim.api.nvim_win_get_position(a), vim.api.nvim_win_get_position(b)
    if pa[2] ~= pb[2] then return pa[2] < pb[2] end
    return pa[1] < pb[1]
  end)
  return wins
end
-- the window's number (same as C-w q / C-w 1..9), shown first in its winbar
function _G.window_number(win)
  for i, w in ipairs(numbered_wins()) do if w == win then return i end end
end
local function pick_window()
  local wins = numbered_wins()
  local labels = {}
  for i, w in ipairs(wins) do
    if i > 9 then break end
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "       ", "   " .. i .. "   ", "       " })
    local width, height = vim.api.nvim_win_get_width(w), vim.api.nvim_win_get_height(w)
    local label = vim.api.nvim_open_win(buf, false, {
      relative = "win", win = w, width = 7, height = 3, style = "minimal", focusable = false, zindex = 250,
      row = math.max(0, math.floor(height / 2) - 1), col = math.max(0, math.floor(width / 2) - 3),
    })
    vim.wo[label].winhighlight = "Normal:WindowNumber"
    labels[#labels + 1] = label
  end
  vim.cmd("redraw")
  local ok, c = pcall(vim.fn.getcharstr)
  for _, l in ipairs(labels) do pcall(vim.api.nvim_win_close, l, true) end
  local n = ok and tonumber(c)
  if n and wins[n] then vim.api.nvim_set_current_win(wins[n]) end
end
-- ctrl+w 1..9: jump straight to the window with that number (same numbering as ctrl+w q)
for i = 1, 9 do
  map("n", "<C-w>" .. i, function() local w = numbered_wins()[i]; if w then vim.api.nvim_set_current_win(w) end end, { desc = "Focus window " .. i })
end
map("n", "<C-w>q", pick_window, { desc = "Number the windows, press a number to jump" })
-- ctrl+w ctrl+w: close buffer, ctrl+w a: close all buffers
map("n", "<C-w><C-w>", function() Snacks.bufdelete() end, { desc = "Close buffer" })
map("n", "<C-w>a", function() Snacks.bufdelete.all() end, { desc = "Close all buffers" })
map("n", "<C-w>T", "<Nop>", { desc = "Disabled: one tab per nvim" })
-- C-w < > + (window width / height by one step) are off: resizing is C-w r and C-w =
for _, k in ipairs({ "<", ">", "+" }) do map("n", "<C-w>" .. k, "<Nop>", { desc = "Disabled: use C-w r" }) end
-- C-w _ and C-w | (maximise the height / width) are off too: C-w c / C / z are the toggles that fill a column / row / the screen
for _, k in ipairs({ "_", "|" }) do map("n", "<C-w>" .. k, "<Nop>", { desc = "Disabled: use C-w c / C / z" }) end
-- C-w s / v (and C-w S, C-w Ctrl-s / Ctrl-v) are off: C-w - splits stacked, C-w \ splits side by side (the :split commands still work)
for _, k in ipairs({ "s", "v", "S", "<C-s>", "<C-v>" }) do map("n", "<C-w>" .. k, "<Nop>", { desc = "Disabled: use C-w - and C-w \\" }) end
-- ctrl+w x closes the current split (the buffer stays open); it replaces the window exchange.
map("n", "<C-w>x", "<cmd>close<cr>", { desc = "Close split" })
map("n", "<C-w><C-x>", "<cmd>close<cr>", { desc = "Close split" })
-- like tmux: ctrl+w z zooms the window to the whole screen and back, ctrl+w c fills its column (full height),
-- ctrl+w C fills its row (full width); press again to put the old sizes back
local function window_toggle(key, grow)
  return function()
    local win = vim.api.nvim_get_current_win()
    local saved = vim.w[win][key]
    if saved and saved.n == #vim.api.nvim_tabpage_list_wins(0) then
      vim.cmd(saved.restore)
      vim.w[win][key] = nil
      return
    end
    vim.w[win][key] = { restore = vim.fn.winrestcmd(), n = #vim.api.nvim_tabpage_list_wins(0) }
    vim.cmd(grow)
  end
end
map("n", "<C-w>z", window_toggle("saved_zoom", "wincmd _ | wincmd |"), { desc = "Zoom window (toggle)" })
map("n", "<C-w>c", window_toggle("saved_col", "wincmd _"), { desc = "Window fills its column (toggle)" })
map("n", "<C-w>C", window_toggle("saved_row", "wincmd |"), { desc = "Window fills its row (toggle)" })
-- ; is : (this also makes flash leave ; alone in every mode); f/t repeat: press f/t again, , goes back
map({ "n", "x" }, ";", ":", { desc = "Command line" })

-- ctrl+k chords
local ck = { "n", "v" }
-- C-w arrows move the window (they replace the built-in C-w arrows, which only focus a window: C-M-hjkl focus)
map(ck, "<C-w><Left>", "<C-w>H", { desc = "Move window left" })
map(ck, "<C-w><Down>", "<C-w>J", { desc = "Move window down" })
map(ck, "<C-w><Up>", "<C-w>K", { desc = "Move window up" })
map(ck, "<C-w><Right>", "<C-w>L", { desc = "Move window right" })
-- Resize mode (C-w r: h narrower, l wider, j shorter, k taller) moves by steps of 10% of the screen (columns for h / l, rows
-- for j / k), so from an even split the sizes land on 50, 40, 30, 20 %. C-w = equalises every window, and again puts the
-- previous sizes back (the saved sizes are dropped when the number of windows changes).
local function resize_step(dir)
  local dw = math.max(1, math.floor(vim.o.columns * 0.10 + 0.5))
  local dh = math.max(1, math.floor((vim.o.lines - vim.o.cmdheight) * 0.10 + 0.5))
  -- The key moves a divider in its direction. A window with a neighbour on the right / below has a divider there, so l / j
  -- grow it and h / k shrink it. The rightmost / bottom-most window only has a divider on its left / top: h / k move that one
  -- left / up, which grows the window, and l / j move it right / down, which shrinks it. (Before, h and k always shrank.)
  local cur = vim.fn.winnr()
  if dir == "h" or dir == "l" then
    local has_right = vim.fn.winnr("l") ~= cur
    if not has_right and vim.fn.winnr("h") == cur then return end -- no divider at all: a resize would only eat the command line
    vim.cmd("vertical resize " .. (((dir == "l") == has_right) and "+" or "-") .. dw)
  else
    local has_below = vim.fn.winnr("j") ~= cur
    if not has_below and vim.fn.winnr("k") == cur then return end
    vim.cmd("resize " .. (((dir == "j") == has_below) and "+" or "-") .. dh)
  end
end
map(ck, "<C-w>=", function()
  local saved = vim.t.equal_saved
  if saved and saved.n == #vim.api.nvim_tabpage_list_wins(0) then
    vim.cmd(saved.cmd)
    vim.t.equal_saved = nil
  else
    vim.t.equal_saved = { n = #vim.api.nvim_tabpage_list_wins(0), cmd = vim.fn.winrestcmd() }
    vim.cmd("wincmd =")
  end
end, { desc = "Equal window sizes (again: back to the previous sizes)" })
-- C-w r: resize mode, like i3 (replaces the built-in C-w r, rotate). h / j / k / l resize the window in 10% steps, = equal sizes (no toggle back),
-- Esc / Enter / q leave; any other key leaves too.
map(ck, "<C-w>r", function()
  -- the mode is shown in the statusline (RESIZE in the mode block, the keys next to it), not as a message
  local function status()
    vim.g.resize_mode = true
    pcall(function() require("saga_breadcrumb").project_colors() end)
    pcall(function() require("lualine").refresh({ place = { "statusline" } }) end)
    vim.wait(30) -- lualine recomputes its bar from a scheduled callback; let it run before the loop blocks on a key
    vim.cmd("redrawstatus")
    -- getcharstr blocks, so draw now: the bar shows RESIZE before the first key
    pcall(vim.api.nvim__redraw, { statusline = true, winbar = true, tabline = true, flush = true })
  end
  status()
  while true do
    local ok, c = pcall(vim.fn.getcharstr)
    if not ok then break end
    if c == "h" or c == "j" or c == "k" or c == "l" then resize_step(c)
    elseif c == "=" then vim.cmd("wincmd =")
    else break end
    -- colorful-winsep redraws its focus border on WinResized, which does not fire while this loop waits for a key, so the old
    -- border stayed behind until the mode ended: draw it by hand after every step
    pcall(function() require("colorful-winsep.view").render() end)
    vim.cmd("redraw")
    status()
  end
  vim.g.resize_mode = false
  pcall(function() require("saga_breadcrumb").project_colors() end)
  vim.cmd("redrawstatus")
end, { desc = "Resize mode (h/j/k/l, = equal, Esc)" })
-- C-w \ splits side by side, C-w - splits stacked (like tmux: \ side by side, - stacked)
map("n", "<C-w>\\", "<cmd>rightbelow vsplit<cr>", { desc = "Split side by side" })
map("n", "<C-w>-", "<cmd>rightbelow split<cr>", { desc = "Split stacked" })

-- leader (SPC) maps, Doom style
map("n", "<leader><leader>", tb("find_files"), { desc = "Find file in project" })
map("n", "<leader>.", tb("find_files", { hidden = true }), { desc = "Find any file" })
map("n", "<leader>,", function() require("buffer_menu").toggle() end, { desc = "Switch buffer" })
map("n", "<leader>:", tb("commands"), { desc = "Command palette" })
map("n", "<leader>ss", tb("current_buffer_fuzzy_find"), { desc = "Search lines in buffer" })
map("n", "<leader>sp", tb("live_grep"), { desc = "Search project" })
map("n", "<leader>sw", function()
  local word = vim.fn.expand("<cword>")
  require("telescope.builtin").live_grep({ default_text = "\\b" .. word .. "\\b", prompt_title = "Whole word: " .. word })
end, { desc = "Search word under cursor (whole word)" })
map("n", "<leader>su", "<cmd>UndotreeToggle<cr>", { desc = "Undo tree" })
map("n", "<leader>bb", function() require("buffer_menu").toggle() end, { desc = "Switch buffer" })
for i = 1, 9 do
  map("n", "<leader>" .. i, function() require("buffer_manager.ui").nav_file(i) end, { desc = "Tab " .. i })
end
-- SPC [ / SPC ]: scroll the tab bar to the hidden tabs on the left / right without changing buffer
map("n", "<leader>[", function() _G.buffer_tab_scroll(-3) end, { desc = "Scroll tabs left" })
map("n", "<leader>]", function() _G.buffer_tab_scroll(3) end, { desc = "Scroll tabs right" })
map("n", "<leader>bS", "<cmd>wall<cr>", { desc = "Save all buffers" })
map("n", "<leader>fR", function() Snacks.rename.rename_file() end, { desc = "Rename file (updates imports)" })
-- Alt-Up / Alt-Down move the line (normal, insert) or the selected lines (visual) up / down, like VSCode; a count moves further
-- (3 Alt-Down), the moved lines are re-indented to fit their new place, and nothing happens at the first / last line
map("n", "<M-Down>", "<Cmd>silent! execute 'move .+' . v:count1<CR>==", { desc = "Move line down" })
map("n", "<M-Up>", "<Cmd>silent! execute 'move .-' . (v:count1 + 1)<CR>==", { desc = "Move line up" })
map("i", "<M-Down>", "<Cmd>silent! move .+1<CR><C-o>==", { desc = "Move line down" })
map("i", "<M-Up>", "<Cmd>silent! move .-2<CR><C-o>==", { desc = "Move line up" })
map("x", "<M-Down>", ":<C-u>silent! '<,'>move '>+1<CR>gv=gv", { desc = "Move selection down" })
map("x", "<M-Up>", ":<C-u>silent! '<,'>move '<-2<CR>gv=gv", { desc = "Move selection up" })
map({ "n", "v" }, "<leader>cf", function()
  require("conform").format({ async = true, lsp_format = "fallback" })
end, { desc = "Format (manual)" })
-- "u" in visual mode lowercases the selection: too easy to hit by mistake (normal-mode u is still undo; gu and U are unchanged)
map({ "x", "s" }, "u", "<Nop>", { desc = "Disabled (visual lowercase)" })
-- lowercase only from a visual selection (v or V), and only by typing guu: the normal-mode gu operator (guu, guiw, gu$...) is off,
-- and a lone gu in visual mode does nothing, so only the full guu runs the real gu on the selection
-- (an operator that does nothing instead of <Nop>, so the keys after it (the u of guu, the iw of guiw) are swallowed and do not run as undo / insert)
function _G.noop_operator() end
map("n", "gu", function() vim.o.operatorfunc = "v:lua.noop_operator"; return "g@" end, { expr = true, desc = "Disabled (lowercase operator, use visual + guu)" })
map("x", "gu", "<Nop>", { desc = "Disabled (type guu)" })
map("x", "guu", "gu", { desc = "Lowercase selection" })
-- SPC c x: Lspsaga workspace diagnostics.
-- SPC c X: the same diagnostics in a flat Telescope list.
map("n", "<leader>cx", "<cmd>Lspsaga show_workspace_diagnostics<cr>", { desc = "Diagnostics (Lspsaga)" })
map("n", "<leader>cX", tb("diagnostics"), { desc = "Diagnostics list (Telescope)" })
-- C-w d / C-w Ctrl-d: the Lspsaga diagnostics of the current buffer only (replaces the built-in C-w d, a float with the cursor's diagnostics)
map("n", "<C-w>d", "<cmd>Lspsaga show_buf_diagnostics<cr>", { desc = "Buffer diagnostics (Lspsaga)" })
map("n", "<C-w><C-d>", "<cmd>Lspsaga show_buf_diagnostics<cr>", { desc = "Buffer diagnostics (Lspsaga)" })
-- merge conflicts
map("n", "<leader>gm", "<cmd>DiffviewOpen<cr>", { desc = "Merge tool (3-way)" })
map("n", "<leader>gq", "<cmd>DiffviewClose<cr>", { desc = "Close merge tool" })
map("n", "]x", "<cmd>GitConflictNextConflict<cr>", { desc = "Next conflict" })
map("n", "[x", "<cmd>GitConflictPrevConflict<cr>", { desc = "Prev conflict" })
map("n", "[u", function() require("treesitter-context").go_to_context(vim.v.count1) end, { desc = "Jump to sticky context (count = levels up)" })
map("n", "<leader>go", "<cmd>GitConflictChooseOurs<cr>", { desc = "Conflict: keep ours" })
map("n", "<leader>gt", "<cmd>GitConflictChooseTheirs<cr>", { desc = "Conflict: keep theirs" })
map("n", "<leader>gb", "<cmd>GitConflictChooseBoth<cr>", { desc = "Conflict: keep both" })
map("n", "<leader>g0", "<cmd>GitConflictChooseNone<cr>", { desc = "Conflict: keep none" })
map("n", "<leader>gr", function() require("gitsigns").reset_hunk() end, { desc = "Revert hunk" })
-- SPC g g: lazygit (floating); SPC g f: lazygit log of this file
map("n", "<leader>gg", function() Snacks.lazygit.open() end, { desc = "Lazygit" })
map("n", "<leader>gf", function() Snacks.lazygit.log_file() end, { desc = "Lazygit: this file's history" })
-- Old versions of a file as ordinary read-only buffers named githist://<hash>/<path>. The content is loaded
-- by a BufReadCmd, so :edit, harpoon and sessions can reopen them. buftype=nofile + nomodifiable: no :w.
vim.api.nvim_create_autocmd("BufReadCmd", {
  pattern = "githist://*",
  callback = function(ev)
    local hash, rel = ev.match:match("^githist://([^/]+)/(.+)$")
    if not hash then return end
    local from = vim.fn.expand("#:p:h")
    local r
    for _, cwd in ipairs({ vim.fn.getcwd(), from ~= "" and from or nil }) do
      r = vim.system({ "git", "show", hash .. ":" .. rel }, { cwd = cwd }):wait()
      if r.code == 0 then break end
    end
    if r.code ~= 0 then
      vim.notify("git show " .. hash .. ":" .. rel .. " failed (file missing at that commit, or not run from the repo)", vim.log.levels.ERROR)
      return
    end
    local lines = vim.split(r.stdout, "\n", { plain = true })
    if lines[#lines] == "" then table.remove(lines) end
    local b = ev.buf
    vim.bo[b].modifiable = true
    vim.api.nvim_buf_set_lines(b, 0, -1, false, lines)
    vim.bo[b].buftype, vim.bo[b].bufhidden, vim.bo[b].swapfile = "nofile", "hide", false
    vim.bo[b].filetype = vim.filetype.match({ filename = rel, contents = lines }) or ""
    vim.bo[b].modifiable, vim.bo[b].readonly, vim.bo[b].modified = false, true, false
  end,
})
-- SPC g v: pick a commit that touched this file, open that version as a read-only buffer.
map("n", "<leader>gv", function()
  local path = vim.api.nvim_buf_get_name(0)
  local dir = vim.fs.dirname(path)
  local rel = vim.system({ "git", "-C", dir, "ls-files", "--full-name", "--", path }):wait().stdout:gsub("%s+$", "")
  if rel == "" then vim.notify("File is not tracked by git", vim.log.levels.WARN) return end
  local act, st = require("telescope.actions"), require("telescope.actions.state")
  require("telescope.builtin").git_bcommits({
    prompt_title = "Open old version (read-only)",
    attach_mappings = function(pb)
      act.select_default:replace(function()
        local hash = st.get_selected_entry().value:sub(1, 8)
        act.close(pb)
        -- the file may have had another path back then (renames): ask git for its name at that commit
        local at = rel
        local out = vim.system({ "git", "-C", dir, "log", "--follow", "--name-only", "--format=C:%h", "--", path }):wait().stdout or ""
        local cur
        for line in out:gmatch("[^\r\n]+") do
          local h = line:match("^C:(%x+)$")
          if h then cur = h:sub(1, 8) == hash and true or false
          elseif cur then at = line break end
        end
        vim.cmd("edit githist://" .. hash .. "/" .. vim.fn.fnameescape(at))
      end)
      return true
    end,
  })
end, { desc = "Open old version of file (read-only)" })
-- SPC g h: history of this file in Diffview (commit list + side-by-side diffs). In the commit panel,
-- X restores the file to the selected commit's version; SPC g q closes it. SPC g H: history of the whole repo.
map("n", "<leader>gh", "<cmd>DiffviewFileHistory %<cr>", { desc = "File history (Diffview)" })
map("n", "<leader>gH", "<cmd>DiffviewFileHistory<cr>", { desc = "Repo history (Diffview)" })
-- SPC g l: git graph (gitgraph.nvim, all branches) in its own tab. Enter on a commit = Diffview of it.
-- Again, q or Alt-q closes it.
map("n", "<leader>gl", function()
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    if vim.b[vim.api.nvim_win_get_buf(w)].git_graph then
      vim.cmd("tabclose " .. vim.api.nvim_tabpage_get_number(vim.api.nvim_win_get_tabpage(w)))
      return
    end
  end
  local dir = vim.fn.expand("%:p:h")
  if dir == "" or vim.fn.isdirectory(dir) == 0 then dir = vim.fn.getcwd() end
  if vim.system({ "git", "-C", dir, "rev-parse", "--git-dir" }):wait().code ~= 0 then
    vim.notify("Not in a git repository", vim.log.levels.WARN)
    return
  end
  vim.cmd("tabnew")
  vim.cmd("tcd " .. vim.fn.fnameescape(dir))
  require("gitgraph").draw({}, { all = true, max_count = 5000 })
  local buf = vim.api.nvim_get_current_buf()
  vim.b[buf].git_graph = true
  local close = function() vim.cmd("tabclose") end
  for _, key in ipairs({ "q", "<A-q>", "<leader>gl" }) do
    vim.keymap.set("n", key, close, { buffer = buf, desc = "Close git graph" })
  end
end, { desc = "Git graph (toggle)" })

-- terminal: toggle a bottom terminal, 35% of the screen high (keeps its shell alive when hidden)
local term = { buf = nil, win = nil }
local function toggle_term()
  if term.win and vim.api.nvim_win_is_valid(term.win) then
    vim.api.nvim_win_hide(term.win)
    term.win = nil
    return
  end
  vim.cmd("botright split")
  vim.api.nvim_win_set_height(0, math.floor(vim.o.lines * 0.35)) -- 35% of the screen
  term.win = vim.api.nvim_get_current_win()
  if term.buf and vim.api.nvim_buf_is_valid(term.buf) then
    vim.api.nvim_win_set_buf(term.win, term.buf)
  else
    vim.cmd("terminal")
    term.buf = vim.api.nvim_get_current_buf()
    vim.bo[term.buf].buflisted = false
  end
  vim.cmd("startinsert")
end
map("n", "<leader>ot", toggle_term, { desc = "Toggle terminal" })
-- Ctrl+\ toggles the terminal too; in terminal mode it is Ctrl+\ Ctrl+\ (a lone Ctrl+\ starts nvim's <C-\><C-n>)
map("n", "<C-\\>", toggle_term, { desc = "Toggle terminal" })
map("t", "<C-\\><C-\\>", toggle_term, { desc = "Toggle terminal" })
-- Esc Esc leaves terminal mode (a single Esc still goes to the program inside, e.g. vim / fzf)
map("t", "<Esc><Esc>", [[<C-\><C-n>]], { desc = "Leave terminal mode" })

-- Alt-q (or SPC q): close the popups (quickfix, help, grug-far, undo tree, floats, bottom terminal), keep the files
local popup_ft = { qf = true, help = true, checkhealth = true, ["grug-far"] = true, ["grug-far-history"] = true }
local function close_popups()
  if vim.fn.mode() == "t" then vim.cmd("stopinsert") end
  if term.win and vim.api.nvim_win_is_valid(term.win) then
    pcall(vim.api.nvim_win_hide, term.win)
    term.win = nil
  end
  -- the undo tree is two windows (tree + diff panel); its own hide command closes both
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "undotree" then
      pcall(vim.cmd, "UndotreeHide")
      break
    end
  end
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    -- closing one popup can take others with it (a results panel can close its preview float), so the window
    -- from the list may already be gone; check each one right before touching it
    if vim.api.nvim_win_is_valid(win) then
      local buf = vim.api.nvim_win_get_buf(win)
      local ft = vim.bo[buf].filetype
      local floating = vim.api.nvim_win_get_config(win).relative ~= ""
      if (popup_ft[ft] or floating) and not ft:match("^snacks_notif") then
        pcall(vim.api.nvim_win_close, win, false) -- fails harmlessly on the last window
      end
    end
  end
end
map({ "n", "i", "t" }, "<M-q>", close_popups, { desc = "Close popups" })
map("n", "<leader>q", close_popups, { desc = "Close popups" })

-- alt+. = code action (Ctrl-. is not used: tmux does not pass it on)
function _G.code_action()
  vim.lsp.buf.code_action({ filter = function(action) return not action.disabled end })
end
map({ "n", "i", "v" }, "<M-.>", _G.code_action, { desc = "Code action" })

-- SPC o m: markdown PREVIEW mode: the buffer is rendered in place (render-markdown.nvim) and read-only: no insert or change keys, the
-- cursor line looks like the others, the statusline says PREVIEW in violet, q (or SPC o m again) leaves it.
local VIEW_NOP = { "i", "I", "a", "A", "o", "O", "c", "C", "s", "S", "r", "R", "x", "X", "d", "D", "p", "P", "J", "u", "U", "<C-r>", ".", "<", ">", "=", "~", "gi", "gI", "gu", "gU", "g~", "gJ", "<Del>", "<BS>", "<CR>" }
function _G.markdown_view_toggle(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  local rm = require("render-markdown")
  if not vim.b[buf].markdown_view then
    vim.b[buf].markdown_view = true
    vim.b[buf].markdown_view_prev = { modifiable = vim.bo[buf].modifiable, readonly = vim.bo[buf].readonly }
    vim.api.nvim_buf_call(buf, function() rm.buf_enable() end)
    vim.bo[buf].modifiable = false
    for _, k in ipairs(VIEW_NOP) do vim.keymap.set("n", k, "<Nop>", { buffer = buf, nowait = true }) end
    vim.keymap.set("n", "q", function() _G.markdown_view_toggle(buf) end, { buffer = buf, nowait = true, desc = "Leave the preview mode" })
    -- mouse wheel moves the cursor 3 lines instead of scrolling the view: a wide table is drawn as virtual lines over its hidden real
    -- lines, and scrolling the view (wheel, C-y) gets stuck just below it and redraws one line over and over. j / k go through fine.
    vim.keymap.set({ "n", "x" }, "<ScrollWheelUp>", "3k", { buffer = buf, desc = "Preview: up 3 lines" })
    vim.keymap.set({ "n", "x" }, "<ScrollWheelDown>", "3j", { buffer = buf, desc = "Preview: down 3 lines" })
  else
    vim.b[buf].markdown_view = nil
    for _, k in ipairs(VIEW_NOP) do pcall(vim.keymap.del, "n", k, { buffer = buf }) end
    pcall(vim.keymap.del, "n", "q", { buffer = buf })
    for _, k in ipairs({ "<ScrollWheelUp>", "<ScrollWheelDown>" }) do pcall(vim.keymap.del, { "n", "x" }, k, { buffer = buf }) end
    local prev = vim.b[buf].markdown_view_prev or {}
    vim.bo[buf].modifiable = prev.modifiable ~= false
    vim.api.nvim_buf_call(buf, function() rm.buf_disable() end)
  end
  vim.cmd.redrawstatus()
  pcall(function() require("incline").refresh() end)
  pcall(function() -- sticky header off in the preview, back on after (on_attach in the treesitter-context spec)
    local tc = require("treesitter-context")
    if tc.enabled() then tc.enable() end
  end)
end
-- SPC o m: toggle the markdown preview mode in markdown buffers
vim.api.nvim_create_autocmd("FileType", {
  pattern = "markdown",
  callback = function(ev)
    map("n", "<leader>om", function() _G.markdown_view_toggle(ev.buf) end, { buffer = ev.buf, desc = "Markdown preview mode (view only, q quits)" })
  end,
})
-- VSCode-style keys, kept alongside the SPC ones
map("n", "<C-t>", tb("lsp_dynamic_workspace_symbols"), { desc = "Find symbol in workspace" })
-- Ctrl+V pastes from the system clipboard in insert mode only (elsewhere it keeps its default)
map("i", "<C-v>", "<C-r><C-p>+", { desc = "Paste" })
map("n", "<C-S-t>", tb("lsp_document_symbols"), { desc = "Find symbol in this file" })
map("n", "<leader>so", "<cmd>Lspsaga outline<cr>", { desc = "Document outline tree" })

-- change directory
map("n", "<leader>cd", function()
  vim.cmd("cd %:p:h")
  vim.notify("cwd: " .. vim.fn.getcwd())
end, { desc = "cd to this file's folder" })
map("n", "<leader>cD", function()
  local root = vim.fn.systemlist("git -C " .. vim.fn.shellescape(vim.fn.expand("%:p:h")) .. " rev-parse --show-toplevel")[1]
  if vim.v.shell_error == 0 and root then
    vim.cmd("cd " .. vim.fn.fnameescape(root))
    vim.notify("cwd: " .. root)
  else
    vim.notify("not in a git repo", vim.log.levels.WARN)
  end
end, { desc = "cd to git root" })
map("n", "<leader>hb", tb("keymaps"), { desc = "Search keybinds" })
map("n", "<leader>hk", tb("keymaps"), { desc = "Search keybinds" })

-- SPC r c / :Reload: apply config changes without closing. lazy.nvim does not support re-sourcing init.lua, so this saves
-- everything, writes a session, and restarts nvim (:restart, nvim 0.12+) into that session: same files, windows and
-- cursor, fresh config. It stops if a buffer cannot be saved or a terminal job is still running (nothing is lost then).
local function reload_config()
  local state = vim.fn.stdpath("state")
  local session, runner = state .. "/reload-session.vim", state .. "/reload-run.vim"
  local ok, err = pcall(function()
    vim.cmd("wall")
    vim.cmd("mksession! " .. vim.fn.fnameescape(session))
    -- the session builds its windows (sizes, scroll positions) before the winbar exists, and the winbar then takes a line from every
    -- window: the layout shifts. So the winbar is on (globally) while the session loads, then each window gets its real value.
    vim.fn.writefile({
      [[lua pcall(function() require("saga_breadcrumb").setup() end); vim.go.winbar = "%!v:lua.saga_breadcrumb()"]],
      "source " .. vim.fn.fnameescape(session),
      [[lua vim.go.winbar = ""; pcall(function() require("saga_breadcrumb").install() end)]],
    }, runner)
    vim.cmd("restart source " .. vim.fn.fnameescape(runner))
  end)
  if not ok then vim.notify("Reload cancelled: " .. tostring(err), vim.log.levels.WARN) end
end
map("n", "<leader>rc", reload_config, { desc = "Reload the config (restart, keep the session)" })
vim.api.nvim_create_user_command("Reload", reload_config, { desc = "Reload the config (restart, keep the session)" })

-- diagnose stray multiple cursors: when vim-visual-multi starts, say which keys were typed just before (also kept in
-- ~/.local/state/nvim/vm-start.log), so the real trigger can be found
do
  local recent = {}
  vim.on_key(function(_, typed)
    if typed and typed ~= "" then
      recent[#recent + 1] = vim.fn.keytrans(typed)
      if #recent > 12 then table.remove(recent, 1) end
    end
  end)
  -- vim-visual-multi sets buffer-local insert maps (<CR>, <Tab> ...) and unmaps them when it ends, which also deletes blink.cmp's own buffer
  -- maps on the same keys (blink only applies its maps once per buffer): afterwards Enter was a plain newline, not "accept". Put blink's
  -- maps back when the multiple cursors end.
  vim.api.nvim_create_autocmd("User", {
    pattern = "visual_multi_exit",
    callback = function(ev)
      local buf = vim.api.nvim_get_current_buf()
      vim.schedule(function()
        if not vim.api.nvim_buf_is_valid(buf) or vim.api.nvim_get_current_buf() ~= buf then return end
        local ok, err = pcall(function()
          local apply = require("blink.cmp.keymap.apply")
          for _, m in ipairs(vim.api.nvim_buf_get_keymap(buf, "i")) do
            if m.desc and vim.startswith(m.desc, apply.DESC_PREFIX) then pcall(vim.api.nvim_buf_del_keymap, buf, "i", m.lhs) end
          end
          local keymap = require("blink.cmp.keymap")
          apply.keymap_to_current_buffer(keymap.get_mappings(require("blink.cmp.config").keymap, "default"))
        end)
        if not ok then vim.notify("blink maps not restored after multi-cursor: " .. tostring(err), vim.log.levels.WARN) end
      end)
    end,
  })
  -- While the multiple cursors run, vim-visual-multi's own buffer <CR> (a newline at every cursor) replaces blink's, so Enter on a selected
  -- suggestion did not complete it. Enter now accepts the selected suggestion first (the edit is copied to every cursor), else it is
  -- VM's Enter. VM removes its buffer maps, this one included, when it ends.
  vim.api.nvim_create_autocmd("User", {
    pattern = "visual_multi_start",
    callback = function()
      local buf = vim.api.nvim_get_current_buf()
      vim.schedule(function()
        if not vim.api.nvim_buf_is_valid(buf) then return end
        vim.keymap.set("i", "<CR>", function()
          local ok, cmp = pcall(require, "blink.cmp")
          if ok and cmp.is_menu_visible() and cmp.accept() then return end
          vim.api.nvim_feedkeys(vim.keycode("<Plug>(VM-I-Return)"), "m", false)
        end, { buffer = buf, nowait = true, desc = "VM: accept the suggestion, else newline at every cursor" })
      end)
    end,
  })
  vim.api.nvim_create_autocmd("User", {
    pattern = "visual_multi_start",
    callback = function()
      local line = os.date("%F %T") .. "  mode=" .. vim.fn.mode() .. "  ft=" .. vim.bo.filetype .. "  keys: " .. table.concat(recent, " ")
      local f = io.open(vim.fn.stdpath("state") .. "/vm-start.log", "a")
      if f then f:write(line .. "\n") f:close() end
      vim.schedule(function() vim.notify("Multi-cursor started. Last keys: " .. table.concat(recent, " "), vim.log.levels.WARN) end)
    end,
  })
end

-- rename / move through oil also updates imports. Runs BEFORE oil moves the file (the server has to see the old path), with real
-- paths (oil gives "oil:///..." urls); oil's own LSP hook is off (it never matched ts_ls), so the edits are not applied twice.
-- The edited files stay open and unsaved, like Space f R.
vim.api.nvim_create_autocmd("User", {
  pattern = "OilActionsPre",
  callback = function(event)
    local oil_util = require("oil.util")
    for _, a in ipairs(event.data.actions or {}) do
      if a.type == "move" then
        local s1, from = oil_util.parse_url(a.src_url)
        local s2, to = oil_util.parse_url(a.dest_url)
        if s1 == "oil://" and s2 == "oil://" and from and to then
          Snacks.rename.on_rename_file((from:gsub("/$", "")), (to:gsub("/$", "")))
        end
      end
    end
  end,
})

-- bottom statusline: flags, diagnostic counts, position.
-- Order: error, warning, hint, info. Each count has an icon; a zero is plain, a non-zero count is colored.
-- Error, warning and hint always show; info is rare, so it only shows when there is one (4th field).
local diag_items = {
  { vim.diagnostic.severity.ERROR, "\u{f057}", "DiagnosticError", true },
  { vim.diagnostic.severity.WARN, "\u{f071}", "DiagnosticWarn", true },
  { vim.diagnostic.severity.HINT, "\u{f0eb}", "DiagnosticHint", true }, -- e.g. "declared but never read"
  { vim.diagnostic.severity.INFO, "\u{f05a}", "DiagnosticInfo", false },
}
function _G.diag_status()
  local c = vim.diagnostic.count(0)
  local out = {}
  for _, d in ipairs(diag_items) do
    local n = c[d[1]] or 0
    if n > 0 or d[4] then
      table.insert(out, (n > 0 and "%#" .. d[3] .. "#" or "%*") .. d[2] .. " " .. n .. "%*")
    end
  end
  return table.concat(out, "  ") .. " "
end
-- current project: the working directory (follows :cd, so also Oil's `)
function _G.project_name()
  return "[" .. vim.fn.fnamemodify(vim.fn.getcwd(), ":t"):gsub("%%", "%%%%") .. "]"
end
-- git branch of the working directory, e.g. [ main]; empty outside a repo.
-- Watches the git dir (git replaces HEAD by rename, so a watch on the file itself would go stale),
-- so a checkout from any terminal shows up right away. Detached HEAD shows the short commit.
local git_branch, git_dir, git_watcher = "", "", nil
local git_refresh
local function git_watch(dir)
  if dir == git_dir then return end
  git_dir = dir
  if git_watcher then git_watcher:close() git_watcher = nil end
  if dir == "" then return end
  git_watcher = vim.uv.new_fs_event()
  git_watcher:start(dir, {}, vim.schedule_wrap(function(_, file)
    if file == "HEAD" then git_refresh() end
  end))
end
git_refresh = function()
  local cwd = vim.fn.getcwd()
  local function git(args, cb)
    vim.system(vim.list_extend({ "git", "-C", cwd }, args), { text = true }, vim.schedule_wrap(function(r)
      if cwd == vim.fn.getcwd() then cb(r.code == 0 and vim.trim(r.stdout) or "") end -- drop results from before a :cd
    end))
  end
  local function show(name)
    git_branch = name
    vim.cmd.redrawstatus()
  end
  git({ "rev-parse", "--absolute-git-dir" }, function(dir)
    git_watch(dir)
    if dir == "" then return show("") end
    git({ "branch", "--show-current" }, function(name)
      if name ~= "" then return show(name) end
      git({ "rev-parse", "--short", "HEAD" }, show)
    end)
  end)
end
function _G.git_status()
  return git_branch == "" and "" or "[%#StatusBranch#\u{f418}%* " .. git_branch:gsub("%%", "%%%%") .. "]"
end
vim.api.nvim_create_autocmd({ "DirChanged", "FocusGained" }, { callback = git_refresh }) -- FocusGained: catches a `git init`
vim.api.nvim_create_autocmd("DirChanged", { callback = function() vim.cmd.redrawstatus() end })
git_refresh()
-- file language with its icon (nvim-web-devicons), lowercase, e.g. [ typescript]; no icon if it has none,
-- nothing without a filetype
function _G.lang_status()
  local ft = vim.bo.filetype
  if ft == "" then return "" end
  local mark = ""
  local ok, devicons = pcall(require, "nvim-web-devicons")
  if ok then
    local icon, hl = devicons.get_icon_by_filetype(ft)
    if icon then mark = (hl and "%#" .. hl .. "#" or "") .. icon .. "%* " end
  end
  return " [" .. mark .. ft:lower() .. "]"
end
-- [+] modified, [RO], [Help]... with a space in front, nothing when there are none
function _G.flags_status()
  -- old file versions (githist://): just a read-only marker, the name is in the tabline
  if vim.api.nvim_buf_get_name(0):match("^githist://") then return " [READ-ONLY]" end
  local f = vim.api.nvim_eval_statusline("%m%r%h%w", {}).str
  return f == "" and "" or " " .. f
end
-- the file path and symbol breadcrumb live in the winbar (Lspsaga), so the statusline
-- only names windows that have no winbar: terminal, help, quickfix, Oil...
-- githist://<hash>/<path/to/file> -> "<hash>/file", nil for any other name
function _G.githist_label(name)
  local hash, rel = (name or ""):match("^githist://([^/]+)/(.+)$")
  return hash and (hash .. "/" .. vim.fs.basename(rel)) or nil
end
function _G.name_status()
  if _G.githist_label(vim.api.nvim_buf_get_name(0)) then return "" end
  return (vim.bo.buftype ~= "" or vim.bo.filetype == "oil") and " %t" or ""
end
-- dark yellow for the changed-lines count (re-applied after a colorscheme change, which clears custom groups)
local function diff_changed_hl()
  vim.api.nvim_set_hl(0, "StatusDiffChanged", { fg = "#fce566" })
  vim.api.nvim_set_hl(0, "StatusBranch", { fg = "#8fabc4" }) -- branch icon
  vim.api.nvim_set_hl(0, "TabModified", { fg = "#e0d48e" }) -- blue: path + dot of an unsaved buffer in the tabline
  vim.api.nvim_set_hl(0, "WinSeparator", { fg = "#525053" }) -- inactive window dividers: dark grey, so the active teal one stands out
end
diff_changed_hl()
vim.api.nvim_create_autocmd("ColorScheme", { callback = diff_changed_hl })
-- diff mode: changed lines light blue instead of Alabaster's yellow, changed words a stronger blue
local function diff_colors()
  vim.api.nvim_set_hl(0, "DiffChange", { bg = "#2b4a52" })
  vim.api.nvim_set_hl(0, "DiffText", { bg = "#3d7a86", bold = true })
end
diff_colors()
vim.api.nvim_create_autocmd("ColorScheme", { callback = diff_colors })
-- lines added / changed / removed in the current buffer (from gitsigns), each with an icon
-- (plus / pencil / minus square) and colored; zeros are left out
function _G.diff_status(buf)
  local d = vim.b[buf or 0].gitsigns_status_dict
  if not d then return "" end
  local out = ""
  for _, x in ipairs({
    { d.added, "\u{f0fe}", "Added" },
    { d.changed, "\u{f14b}", "StatusDiffChanged" },
    { d.removed, "\u{f146}", "Removed" },
  }) do
    if (x[1] or 0) > 0 then out = out .. "  %#" .. x[3] .. "#" .. x[2] .. " " .. x[1] .. "%*" end
  end
  return out
end
-- macro being recorded, e.g. "● @q"
function _G.macro_status()
  local reg = vim.fn.reg_recording()
  return reg == "" and "" or "%#DiagnosticError#\u{f111} @" .. reg .. "%*  "
end
-- match under the cursor while a search highlight is on, e.g. "[3/12] "; Esc clears it
function _G.search_status()
  if vim.v.hlsearch == 0 then return "" end
  local ok, s = pcall(vim.fn.searchcount, { maxcount = 999, timeout = 100 })
  if not ok or not s.total or s.total == 0 then return "" end
  return ("[%d/%d%s] "):format(s.current, s.total, s.incomplete == 0 and "" or "+")
end
-- the statusline doesn't redraw by itself when these change
vim.api.nvim_create_autocmd({ "RecordingEnter", "RecordingLeave", "CmdlineLeave" }, {
  callback = function() vim.schedule(vim.cmd.redrawstatus) end,
})
vim.api.nvim_create_autocmd("User", {
  pattern = "GitSignsUpdate",
  callback = function() vim.cmd.redrawstatus() vim.cmd.redrawtabline() end, -- the diff counts are in the tabline
})
vim.opt.statusline = "%{%v:lua.project_name()%}%{%v:lua.git_status()%}%{%v:lua.name_status()%}%{%v:lua.flags_status()%} %#NonText#•%* %{%v:lua.diag_status()%}%#NonText#•%*%=%{%v:lua.macro_status()%}%{v:lua.search_status()}%l:%c %P%{%v:lua.lang_status()%}"

-- Top row (tabline): the open buffers as tabs, like VSCode, in the Buffer manager's order (SPC b b to reorder by hand).
-- SPC 1-9 jump to the Nth tab. The file path, unsaved dot and git counts are in each window's winbar (lua/saga_breadcrumb.lua).
local function tab_colors()
  local fill = vim.api.nvim_get_hl(0, { name = "TabLineFill", link = false })
  -- the tab row is a little darker than the theme's TabLineFill (#e2eeee); the statusline's section c uses the same colour
  local bg = 0x1d1d1d
  vim.api.nvim_set_hl(0, "BufTab", { fg = 0x999999, bg = bg })
  vim.api.nvim_set_hl(0, "BufTabMod", { fg = 0x73cef4, bg = bg })
  vim.api.nvim_set_hl(0, "BufTabSel", { fg = 0xeeeeee, bg = 0x282828, bold = true })
  vim.api.nvim_set_hl(0, "BufTabSelMod", { fg = 0x73cef4, bg = 0x282828, bold = true })
  vim.api.nvim_set_hl(0, "BufTabFill", { fg = 0x999999, bg = bg })
  local err = vim.api.nvim_get_hl(0, { name = "DiagnosticError", link = false }).fg or 0xb3261e
  vim.api.nvim_set_hl(0, "BufTabErr", { fg = err, bg = bg })
  vim.api.nvim_set_hl(0, "BufTabSelErr", { fg = err, bg = 0x282828, bold = true })
  -- the strip on the left of the current tab: the theme's function colour (blue in koda-glade)
  local fn = vim.api.nvim_get_hl(0, { name = "Function", link = false }).fg or 0x325cc0
  local function darker(c, k) return math.floor(bit.rshift(c, 16) % 256 * k) * 65536 + math.floor(bit.rshift(c, 8) % 256 * k) * 256 + math.floor(c % 256 * k) end
  vim.api.nvim_set_hl(0, "BufTabStrip", { fg = fn, bg = 0x282828 })
end
-- harpoon slots (right end of the tab row): the tab colours with a green tint, so they read as another group of tabs
local function harpoon_colors()
  vim.api.nvim_set_hl(0, "HarpTab", { fg = 0xb8c665, bg = 0x464632 })
  vim.api.nvim_set_hl(0, "HarpTabSel", { fg = 0x282828, bg = 0xb8c665, bold = true })
  vim.api.nvim_set_hl(0, "HarpTabIcon", { fg = 0x282828, bg = 0x9faa00 })
  vim.api.nvim_set_hl(0, "HarpTabArrow", { fg = 0x9faa00, bg = 0x1d1d1d })
end
harpoon_colors()
vim.api.nvim_create_autocmd("ColorScheme", { callback = harpoon_colors })
function _G.harpoon_tab_click(i) pcall(function() require("harpoon"):list():select(i) end) end
-- "󰀱 1 2 3": an icon chip, then one small chip per slot, the slot of the current file brighter. Nothing (and no reserved room)
-- while the harpoon list is empty. Returns the string and its display width.
local function harpoon_block()
  local ok, harpoon = pcall(require, "harpoon")
  if not ok then return "", 0 end
  local items = harpoon:list().items
  if #items == 0 then return "", 0 end
  local current = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":.")
  local out, w = { "%#HarpTabArrow#\u{e0b2}%#HarpTabIcon# \u{f0031} " }, 5
  for i, item in ipairs(items) do
    out[#out + 1] = "%" .. i .. "@v:lua.harpoon_tab_click@" .. (item.value == current and "%#HarpTabSel#" or "%#HarpTab#") .. " " .. i .. " %X"
    w = w + 3
  end
  return table.concat(out) .. "%#BufTabFill#", w
end
tab_colors()
vim.api.nvim_create_autocmd("ColorScheme", { callback = tab_colors })
function _G.buffer_tab_click(n) pcall(function() require("buffer_manager.ui").nav_file(n) end) end
-- scroll the bar by d tabs without changing buffer; any buffer switch goes back to following the current tab
function _G.buffer_tab_scroll(d)
  _G.tab_first = math.max(1, math.min((_G.tab_first or _G.tab_lo or 1) + d, math.max(1, _G.tab_count or 1)))
  vim.cmd.redrawtabline()
end
function _G.buffer_tab_arrow(n) _G.buffer_tab_scroll(n == 1 and -3 or 3) end
vim.api.nvim_create_autocmd("BufEnter", { callback = function() _G.tab_first = nil end })
-- Keys block of the tab row, between the logo and the tabs, fixed width so the tabs never move: a keyboard icon, then the last keys
-- typed (dim), the ones of a command still waiting for more (bold: 30, d2, "a) and a macro being recorded (red). Coloured like the
-- cool cyan, its own accent (it does not follow the mode).
local KEYS_W = 6
local key_hist = {} -- { t = "j", w = 1 }, newest last
local key_names = {
  ["<Esc>"] = "\u{238b}", ["<CR>"] = "\u{21b5}", ["<Space>"] = "\u{2423}", ["<BS>"] = "\u{232b}", ["<Tab>"] = "\u{21e5}",
  ["<S-Tab>"] = "\u{21e4}", ["<Left>"] = "\u{2190}", ["<Down>"] = "\u{2193}", ["<Up>"] = "\u{2191}", ["<Right>"] = "\u{2192}",
  ["<Del>"] = "\u{2326}", ["<lt>"] = "<", ["<Bar>"] = "|", ["<NL>"] = "\u{21b5}",
}
local keys_redraw = false
vim.on_key(function(_, typed)
  if not typed or typed == "" then return end
  local k = vim.fn.keytrans(typed)
  local i = 1
  while i <= #k do
    local s, e = k:find("^<[^>]+>", i)
    if not s then
      local ch = vim.fn.strpart(k, i - 1, 1, true)
      s, e = i, i - 1 + #ch
    end
    local tok = k:sub(s, e)
    i = e + 1
    -- not keys: the mouse, focus, and nvim's internal codes (keytrans shows those as ~@ or <fd>)
    if not (tok:find("Mouse") or tok:find("Scroll") or tok:find("Drag") or tok:find("Release") or tok:find("Focus")
        or tok == "<Ignore>" or tok == "~@" or tok:find("^<%x%x>$")) then
      local name = key_names[tok] or tok:gsub("^<C%-(.)>$", function(c) return "^" .. c:lower() end):gsub("^<[MA]%-(.+)>$", "M-%1")
      key_hist[#key_hist + 1] = { t = name, w = vim.fn.strdisplaywidth(name) }
      if #key_hist > 20 then table.remove(key_hist, 1) end
    end
  end
  if not keys_redraw then
    keys_redraw = true
    vim.schedule(function() keys_redraw = false; vim.cmd.redrawtabline() end) -- once per burst of keys, outside the key callback
  end
end)
vim.api.nvim_create_autocmd("ModeChanged", { callback = function() vim.schedule(function() vim.cmd.redrawtabline() end) end })
local function mix(a, b, t) -- colour a moved t of the way to colour b
  local function ch(c, sh) return bit.rshift(c, sh) % 256 end
  local function m(sh) return math.floor(ch(a, sh) * (1 - t) + ch(b, sh) * t + 0.5) * 2 ^ sh end
  return m(16) + m(8) + m(0)
end
local function keys_block(fill)
  -- its own accent (cool cyan), not the mode colour of the winbar's project block
  local bg, fg = 0x335261, 0xb3deef
  local set = vim.api.nvim_set_hl
  set(0, "BufKeysIcon", { fg = fg, bg = bg })
  set(0, "BufKeysDim", { fg = mix(fg, bg, 0.5), bg = bg })
  set(0, "BufKeysPend", { fg = fg, bg = bg, bold = true })
  set(0, "BufKeysRec", { fg = 0xf43753, bg = bg, bold = true })
  set(0, "BufKeysArrow", { fg = bg, bg = fill })
  local raw = vim.g.resize_mode and "" or vim.api.nvim_eval_statusline("%S", {}).str
  -- a control key waiting for more (C-w) comes back from nvim as raw internal bytes (~@ and 0xfd): not readable, so it is cleaned
  -- away and the newest key of the history is the pending one
  local pending = vim.trim(raw:gsub("~@", ""):gsub("[\128-\255]", ""))
  local ctrl_pending = raw ~= "" and pending == ""
  local hist = vim.list_slice(key_hist)
  -- the pending keys are the newest ones: show them bold instead of dim. The last one may not be in the history yet (nvim draws the
  -- pending text before the key callback runs), so drop the longest run of newest keys that is the start of the pending text
  local lower_p, tail, drop = pending:lower(), "", 0
  for k = 1, #hist do
    tail = hist[#hist - k + 1].t:lower() .. tail
    if lower_p:sub(1, #tail) == tail then drop = k else break end
  end
  for _ = 1, drop do table.remove(hist) end
  if ctrl_pending and #hist > 0 then pending = hist[#hist].t; table.remove(hist) end
  local rec = vim.fn.reg_recording()
  local left = rec ~= "" and "@" .. rec .. " " or ""
  local room = KEYS_W - vim.fn.strdisplaywidth(left) - vim.fn.strdisplaywidth(pending)
  if room < 0 then pending = vim.fn.strcharpart(pending, vim.fn.strchars(pending) + room); room = 0 end
  local dim, used = {}, 0
  for i = #hist, 1, -1 do
    if used + hist[i].w > room then break end
    table.insert(dim, 1, hist[i].t)
    used = used + hist[i].w
  end
  local pad = string.rep(" ", math.max(0, room - used))
  return "%#BufKeysIcon# \u{f030c} "
    .. (left ~= "" and "%#BufKeysRec#" .. left or "") .. "%#BufKeysDim#" .. table.concat(dim):gsub("%%", "%%%%")
    .. "%#BufKeysPend#" .. pending:gsub("%%", "%%%%") .. "%#BufKeysDim#" .. pad .. " %#BufKeysArrow#\u{e0b0}%#BufTabFill#"
end
-- file icons in the Buffer manager menu (SPC , / C-b): inline virtual text drawn from each line's current text and redrawn after every
-- change (dd, p, edits), so they follow the lines; the text of the lines (what the plugin reads back) is not changed.
do
  local ns_icons = vim.api.nvim_create_namespace("buffer_manager_icons")
  local icon_hl = {}
  local function draw(buf)
    if not vim.api.nvim_buf_is_valid(buf) then return end
    local ok, devicons = pcall(require, "nvim-web-devicons")
    if not ok then return end
    vim.api.nvim_buf_clear_namespace(buf, ns_icons, 0, -1)
    for row, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
      local name = line:gsub("^%d+|", ""):match("([^/]+)$") -- drop the "3|" depth prefix, keep the file name
      if name and name ~= "" then
        local icon, color = devicons.get_icon_color(name, vim.fn.fnamemodify(name, ":e"), { default = true })
        if icon then
          local group = "BufMenuIcon" .. (color or ""):gsub("#", "")
          if not icon_hl[group] then
            icon_hl[group] = true
            vim.api.nvim_set_hl(0, group, { fg = color, bg = vim.api.nvim_get_hl(0, { name = "NormalFloat", link = false }).bg })
          end
          vim.api.nvim_buf_set_extmark(buf, ns_icons, row - 1, 0, { virt_text = { { icon .. " ", group } }, virt_text_pos = "inline" })
        end
      end
    end
  end
  vim.api.nvim_create_autocmd("FileType", {
    pattern = "buffer_manager",
    callback = function(ev)
      vim.schedule(function()
        draw(ev.buf) -- the plugin fills the lines right after setting the filetype
        -- the tab numbers: a readable blue (the colour of the statusline's normal-mode block), the current line's number brighter and bold
        vim.api.nvim_set_hl(0, "BufMenuNr", { fg = "#8fabc4" })
        vim.api.nvim_set_hl(0, "BufMenuNrSel", { fg = "#b3deef", bold = true })
        local win = vim.fn.bufwinid(ev.buf)
        if win ~= -1 then vim.wo[win].winhighlight = "LineNr:BufMenuNr,CursorLineNr:BufMenuNrSel" end
      end)
      vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, { buffer = ev.buf, callback = function() draw(ev.buf) end })
    end,
  })
end
-- the buffers in buffer-list order
local function buffer_list()
  -- Read the Buffer manager's list without touching it. (This used to call its update_marks, which adds every listed buffer to
  -- the list: a redraw in the middle of closing the C-b menu put the buffer you had just removed with dd back, the menu then
  -- re-created it, and dd did not close anything.) Buffers it does not know yet go at the end, which is what update_marks does too,
  -- so SPC 1..9, the tab numbers and the number in the incline bar agree.
  local marks, known = {}, {}
  local ok, manager = pcall(require, "buffer_manager")
  for _, m in ipairs(ok and manager.marks or {}) do
    if vim.fn.buflisted(m.buf_id) == 1 and m.buf_name ~= "" then marks[#marks + 1], known[m.buf_id] = m, true end
  end
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    local name = vim.api.nvim_buf_get_name(b)
    if not known[b] and vim.fn.buflisted(b) == 1 and name ~= "" then marks[#marks + 1] = { buf_id = b, buf_name = name } end
  end
  return marks
end
-- a buffer's position in that list (nil when it is not in it, e.g. Oil)
function _G.buffer_index(buf)
  for i, m in ipairs(buffer_list()) do if m.buf_id == buf then return i end end
end
function _G.buffer_tabline()
  local ok, ui = pcall(require, "buffer_manager.ui")
  if not ok then return "" end
  local marks = buffer_list()
  local cur = vim.api.nvim_get_current_buf()
  local seen = {}
  for _, m in ipairs(marks) do
    local t = vim.fn.fnamemodify(m.buf_name, ":t")
    seen[t] = (seen[t] or 0) + 1
  end
  local items, curi = {}, 1
  for i, m in ipairs(marks) do
    local t = vim.fn.fnamemodify(m.buf_name, ":t")
    if seen[t] > 1 then t = vim.fn.fnamemodify(m.buf_name, ":h:t") .. "/" .. t end -- two tabs with one name: add the folder
    -- a long name is cut in the middle so the start and the extension stay visible (side-sdk-clie…roller.test.ts)
    local TAB_MAX = 22
    if vim.fn.strchars(t) > TAB_MAX then
      local keep = TAB_MAX - 1
      local tail = math.floor(keep / 2)
      t = vim.fn.strcharpart(t, 0, keep - tail) .. "…" .. vim.fn.strcharpart(t, vim.fn.strchars(t) - tail)
    end
    local active = m.buf_id == cur
    if active then curi = i end
    local plain = " " .. i .. " " .. t .. " " -- the unsaved dot and the error / warning count are in the winbar (lua/saga_breadcrumb.lua)
    items[i] = { i = i, name = t:gsub("%%", "%%%%"), active = active, w = vim.fn.strdisplaywidth(plain) }
  end
  -- the logo block comes first: white Linux logo, dark red while a language server is attached to this buffer, grey when
  -- there is none
  local logo = "\u{e712}" -- nf-linux-tux, the detailed penguin (nf-fa-linux \u{f17c} was too thin)
  vim.api.nvim_set_hl(0, "BufTabLogo", { fg = 0xffffff, bg = #vim.lsp.get_clients({ bufnr = 0 }) > 0 and 0x8f2f2f or 0x8a8a8a })
  local function arrow(active)
    local fill = vim.api.nvim_get_hl(0, { name = "BufTabFill", link = false }).bg
    local lg = vim.api.nvim_get_hl(0, { name = "BufTabLogo", link = false })
    local kb = keys_block(fill)
    vim.api.nvim_set_hl(0, "BufTabLogoArrow", { fg = lg.bg, bg = vim.api.nvim_get_hl(0, { name = "BufKeysIcon", link = false }).bg }) -- logo > keys block
    return "%#BufTabLogo# " .. logo .. " %#BufTabLogoArrow#\u{e0b0}" .. kb
  end
  local harp, harp_w = harpoon_block()
  if #items == 0 then return arrow(false) .. "%=" .. harp end -- no tab yet (a new project on Oil): the logo is still there
  -- too many tabs for the width: keep the current one and as many neighbours as fit, with < > at the cut ends
  local lo, hi, used = curi, curi, items[curi] and items[curi].w or 0
  local avail = vim.o.columns - 8 - (KEYS_W + 5) - harp_w -- the keys block takes its width off the tabs
  if _G.tab_first then
    -- scrolled by hand (SPC [ / ], or a click on ‹ ›): start at that tab and fill to the right; switching buffer follows again
    lo = math.max(1, math.min(_G.tab_first, #items))
    hi, used = lo, items[lo].w
    while items[hi + 1] and used + items[hi + 1].w <= avail do hi, used = hi + 1, used + items[hi + 1].w end
  else
    local grew = true
    while grew do
      grew = false
      if items[hi + 1] and used + items[hi + 1].w <= avail then hi, used, grew = hi + 1, used + items[hi + 1].w, true end
      if items[lo - 1] and used + items[lo - 1].w <= avail then lo, used, grew = lo - 1, used + items[lo - 1].w, true end
    end
  end
  _G.tab_lo, _G.tab_count = lo, #items
  local out = { arrow(items[lo].active) .. (lo > 1 and "%1@v:lua.buffer_tab_arrow@ \u{2039}%X" or "") }
  for i = lo, hi do
    local it = items[i]
    local base = it.active and "%#BufTabSel#" or "%#BufTab#"
    -- the current tab starts with a strip (a three-eighths block, darker shade of the theme's function colour) where the others have a space
    local lead = it.active and "%#BufTabStrip#\u{258d}" .. base or " "
    out[#out + 1] = "%" .. it.i .. "@v:lua.buffer_tab_click@" .. base .. lead .. it.i .. " " .. it.name .. base .. " %X"
  end
  out[#out + 1] = "%#BufTabFill#" .. (hi < #items and "%2@v:lua.buffer_tab_arrow@ \u{203a}%X" or "") .. "%=" .. harp
  return table.concat(out)
end
vim.api.nvim_create_autocmd({ "BufEnter", "BufAdd", "BufDelete", "BufWipeout", "BufModifiedSet", "BufFilePost", "VimResized", "DiagnosticChanged" }, {
  callback = function() vim.schedule(function() vim.cmd.redrawtabline() end) end,
})
vim.api.nvim_create_autocmd({ "LspAttach", "LspDetach" }, { callback = function() vim.schedule(function() vim.cmd.redrawtabline() end) end }) -- the logo colour
vim.opt.showtabline = 0 -- hidden by default; SPC t t shows it
-- SPC t t: hide / show the whole top row (logo, keys, tabs, harpoon slots); the content is kept, only the row is turned off
map("n", "<leader>tt", function()
  vim.o.showtabline = vim.o.showtabline == 0 and 2 or 0
  vim.cmd.redraw()
end, { desc = "Toggle the tab row" })
vim.opt.tabline = "%{%v:lua.buffer_tabline()%}"

-- cowboy: after LIMIT hjkl/arrow/+/- presses in a row (each less than GAP ms after the previous one, no count), the key is
-- blocked. Blocked presses count as activity, so holding a key stays blocked until you let go for GAP ms; there is no
-- periodic release. Use w b f t / } instead. A count (5j) resets it; nofile buffers (Oil, pickers) are exempt.
local LIMIT, GAP = 8, 300
for _, key in ipairs({ "h", "j", "k", "l", "+", "-", "<Left>", "<Down>", "<Up>", "<Right>" }) do
  local count, last = 0, 0
  vim.keymap.set("n", key, function()
    local now = vim.uv.now()
    if vim.v.count > 0 or now - last > GAP then count = 0 end
    last = now
    if count >= LIMIT and vim.bo.buftype ~= "nofile" then
      -- expr maps run under textlock: nvim-notify opens a window, so defer it
      vim.schedule(function() vim.notify("Hold it Cowboy! 🤠", vim.log.levels.WARN, { icon = "🤠", id = "cowboy" }) end)
      return ""
    end
    count = count + 1
    return key
  end, { expr = true, silent = true })
end

-- :Theme <name> switches the colour scheme for this session (the one at startup is tender).
-- koda-<variant>: dark light moss glade. onedark-<style>: dark darker cool deep warm warmer light.
local themes = { "tender", "hybrid", "kanagawa-dragon", "monokai-pro-spectrum", "tender", "alabaster", "koda-dark", "koda-light", "koda-moss", "koda-glade" }
for _, style in ipairs({ "dark", "darker", "cool", "deep", "warm", "warmer", "light" }) do
  table.insert(themes, "onedark-" .. style)
end
vim.api.nvim_create_user_command("Theme", function(opts)
  local name = opts.args
  local style = name:match("^onedark%-(%a+)$")
  if style then
    vim.opt.background = style == "light" and "light" or "dark"
    require("lazy").load({ plugins = { "onedark.nvim" } })
    require("onedark").setup({ style = style })
    require("onedark").load()
  elseif vim.tbl_contains(themes, name) then
    vim.opt.background = (name == "hybrid" or name == "kanagawa-dragon" or name == "monokai-pro-spectrum" or name == "tender" or name == "koda-dark" or name == "koda-moss") and "dark" or "light"
    vim.cmd.colorscheme(name)
  else
    vim.notify("Theme: unknown '" .. name .. "'. Options: " .. table.concat(themes, ", "), vim.log.levels.WARN)
  end
end, {
  nargs = 1,
  complete = function(arg) return vim.tbl_filter(function(t) return t:find(arg, 1, true) == 1 end, themes) end,
  desc = "Switch colour scheme",
})

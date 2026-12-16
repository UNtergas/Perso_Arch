-- The per-window bar, drawn by incline.nvim at the top right of every window, on the window's own (otherwise empty) winbar row:
--   [errors warnings] | [git added changed removed] | icon filename | index
-- Each part shows only when there is something to show. The filename is red when the buffer has errors and yellow while it is unsaved.
-- The focused window has a background and the mode-coloured number; unfocused windows are plain grey text with no background.
-- The index is the buffer's position in the buffer list (the tab row number), not the window number. While vim-visual-multi runs in the focused window its info takes the bar instead.
local M = {}
local api = vim.api

local FOCUS_BG, FOCUS_FG, DIM, SEP = "#2c353d", "#ddd7cc", "#7d776e", "#6a6560"
local ERR, WARN = "#f43753", "#e0d48e"
local mode_key = { n = "normal", i = "insert", v = "visual", V = "visual", ["\22"] = "visual", s = "visual", S = "visual", R = "replace", c = "command", t = "insert" }

local function fg(name, default)
  local h = api.nvim_get_hl(0, { name = name, link = false })
  return h.fg and string.format("#%06x", h.fg) or default
end

--- a statusline string ("%#Group#text%=") -> incline pieces (only used for vim-visual-multi's info)
local function pieces(s)
  s = s:gsub("%%%%", "\0"):gsub("%%%d*@[^@]*@", ""):gsub("%%X", ""):gsub("%%[=<*]", "")
  local out, group, pos = {}, nil, 1
  while pos <= #s do
    local a, b, name = s:find("%%#([^#]*)#", pos)
    local text = s:sub(pos, (a or #s + 1) - 1):gsub("%z", "%%")
    if text ~= "" then out[#out + 1] = { text, group = group } end
    if not a then break end
    group, pos = name, b + 1
  end
  return out
end

function M.render(props)
  local win, buf, focused = props.win, props.buf, props.focused
  if focused and vim.b[buf].visual_multi then
    local ok, bar = pcall(vim.fn["vm#themes#statusline"])
    if ok and bar ~= "" then return pieces(bar) end
  end
  local name = api.nvim_buf_get_name(buf)
  local ft = vim.bo[buf].filetype
  local label = _G.githist_label and _G.githist_label(name)
  local text, icon, icolor
  if ft == "oil" then
    local ok, oil = pcall(require, "oil")
    local dir = ok and oil.get_current_dir(buf)
    text = dir and vim.fn.fnamemodify(dir, ":~:."):gsub("/$", "") or name
    if text == "" or text == "." then text = vim.fn.fnamemodify(vim.fn.getcwd(vim.fn.win_id2win(win)), ":t") end
    icon = "\u{f024b}"
  elseif label then
    text, icon = label, "\u{f1da}"
  else
    if name == "" then return nil end
    text = vim.fn.fnamemodify(name, ":t")
    local okd, devicons = pcall(require, "nvim-web-devicons")
    if okd then icon, icolor = devicons.get_icon_color(text, vim.fn.fnamemodify(text, ":e"), { default = true }) end
  end

  local dim = not focused
  local function c(color) return dim and DIM or color end
  local out = { { " " } }
  local sections = 0
  local function sep()
    if sections > 0 then out[#out + 1] = { "\u{2502} ", guifg = c(SEP) } end
    sections = sections + 1
  end

  -- errors / warnings of this buffer: only when present
  local count = vim.diagnostic.count(buf)
  local errors, warns = count[vim.diagnostic.severity.ERROR] or 0, count[vim.diagnostic.severity.WARN] or 0
  if errors > 0 or warns > 0 then
    sep()
    if errors > 0 then out[#out + 1] = { "\u{f057} " .. errors .. " ", guifg = c(ERR) } end
    if warns > 0 then out[#out + 1] = { "\u{f071} " .. warns .. " ", guifg = c(WARN) } end
  end

  -- git changes of this buffer (gitsigns): added / changed / removed, zeros left out
  local d = vim.b[buf].gitsigns_status_dict
  if d and ((d.added or 0) > 0 or (d.changed or 0) > 0 or (d.removed or 0) > 0) then
    sep()
    for _, x in ipairs({
      { d.added, "\u{f0fe}", fg("Added", "#b8c665") },
      { d.changed, "\u{f14b}", fg("StatusDiffChanged", "#e0d48e") },
      { d.removed, "\u{f146}", fg("Removed", ERR) },
    }) do
      if (x[1] or 0) > 0 then out[#out + 1] = { x[2] .. " " .. x[1] .. " ", guifg = c(x[3]) } end
    end
  end

  -- icon + filename: red with errors, yellow while unsaved (red and underlined when both)
  sep()
  local modified = vim.bo[buf].modified
  if icon then out[#out + 1] = { icon .. " ", guifg = c(icolor or FOCUS_FG) } end
  local color = errors > 0 and ERR or (modified and WARN or FOCUS_FG)
  out[#out + 1] = { text, guifg = c(color), gui = (errors > 0 and modified) and "underline" or nil }
  if modified then out[#out + 1] = { " \u{f444}", guifg = c(WARN) } end -- the unsaved dot, right after the name
  out[#out + 1] = { " " }

  -- the buffer's index in the buffer list: mode-coloured block in the focused window, plain grey in the others
  local n = _G.buffer_index and _G.buffer_index(buf)
  if n then
    if dim then
      out[#out + 1] = { " " .. n .. " ", guifg = DIM }
    else
      local a = _G.mode_a and _G.mode_a[mode_key[vim.fn.mode():sub(1, 1)] or "normal"] or { fg = "#1b1a1a", bg = "#8fabc4" }
      if vim.b[buf].markdown_view then a = { fg = "#1b1a1a", bg = "#b58ad6" } end -- markdown preview mode (violet, like the statusline)
      out[#out + 1] = { " " .. n .. " ", guifg = a.fg, guibg = a.bg, gui = "bold" }
    end
  end
  return out
end

local function colors()
  api.nvim_set_hl(0, "InclineNormal", { fg = FOCUS_FG, bg = FOCUS_BG })
  api.nvim_set_hl(0, "InclineNormalNC", { fg = DIM, bg = "NONE" })
end

function M.setup()
  colors()
  require("incline").setup({
    window = {
      placement = { horizontal = "right", vertical = "top" },
      margin = { horizontal = { left = 0, right = 1 }, vertical = { top = 0, bottom = 0 } },
      -- the bar sits on the window's winbar row, which is kept empty for it (lua/saga_breadcrumb.lua, M.install), so it never
      -- covers line 1
      overlap = { winbar = true, borders = false }, -- not the split line above it either
      padding = 0,
      zindex = 40,
    },
    hide = { cursorline = false }, -- it has its own row now, so it never needs to step aside
    ignore = {
      unlisted_buffers = false, -- Oil
      buftypes = function(bufnr, buftype)
        if buftype == "" then return false end
        if vim.bo[bufnr].filetype == "oil" then return false end
        return not (_G.githist_label and _G.githist_label(api.nvim_buf_get_name(bufnr))) -- old file versions
      end,
    },
    render = M.render,
  })
  local group = api.nvim_create_augroup("InclineBar", { clear = true })
  api.nvim_create_autocmd("ColorScheme", { group = group, callback = function() vim.schedule(colors) end })
  -- the bar follows the buffer: errors, unsaved state, git counts, the mode colour and VM's info
  api.nvim_create_autocmd({ "DiagnosticChanged", "BufModifiedSet", "ModeChanged", "WinEnter", "WinLeave", "BufEnter", "BufAdd", "BufDelete", "BufWipeout" }, {
    group = group, callback = function() vim.schedule(function() pcall(require("incline").refresh) end) end,
  })
  api.nvim_create_autocmd("User", {
    group = group, pattern = { "GitSignsUpdate", "visual_multi_start", "visual_multi_exit" },
    callback = function() vim.schedule(function() pcall(require("incline").refresh) end) end,
  })
  api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "TextChangedI" }, {
    group = group, callback = function() if vim.b.visual_multi then pcall(require("incline").refresh) end end,
  })
end

return M

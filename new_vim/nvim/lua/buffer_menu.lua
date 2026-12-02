-- The buffer list (SPC , / C-b / SPC b b, buffer_manager.nvim): a bigger window, list-only editing, and a preview of the buffer under the cursor.
--
--  * Only reordering and closing: dd, p / P (and u / C-r, yy, visual d) work. Nothing that types text is allowed: no insert, change, replace, join,
--    case or shift keys, and a line that is not one of the open buffers (pasted from elsewhere) is removed again. New files come from Oil.
--  * Tab toggles a preview of the buffer under the cursor, to the right of the list, with its winbar (project, path, git counts). The menu is
--    reopened when the preview is toggled, so the pair stays centred; the preview setting is kept for the next time.
--  * Bigger: about half the screen wide (a third with the preview) and two thirds high.
local M = {}
local api = vim.api

local preview_on = false
local state = {} -- per open menu: { win, buf, pwin, names = { [line text] = buf_id } }

local function plugin_config() return require("buffer_manager").get_config() end

local function size()
  local cols, lines = vim.o.columns, vim.o.lines
  local height = math.max(12, math.floor(lines * (preview_on and 0.75 or 0.65)))
  if preview_on then
    local mw = math.max(36, math.floor(cols * 0.28))
    local pw = math.max(50, math.floor(cols * 0.52))
    local group = mw + 3 + pw
    local col = math.max(1, math.floor((cols - group) / 2))
    return mw, height, col / math.max(1, cols - mw)
  end
  local mw = math.max(60, math.floor(cols * 0.5))
  return mw, height, 0.5
end

local function close_preview()
  if state.pwin and api.nvim_win_is_valid(state.pwin) then pcall(api.nvim_win_close, state.pwin, true) end
  state.pwin = nil
end

local function show_preview()
  if not preview_on or not state.win or not api.nvim_win_is_valid(state.win) then return close_preview() end
  local row = api.nvim_win_get_cursor(state.win)[1]
  local line = api.nvim_buf_get_lines(state.buf, row - 1, row, false)[1] or ""
  local target = state.names[line]
  if not target or not api.nvim_buf_is_valid(target) then return close_preview() end
  pcall(vim.fn.bufload, target)
  local mr, mc = unpack(api.nvim_win_get_position(state.win))
  local mw, mh = api.nvim_win_get_width(state.win), api.nvim_win_get_height(state.win)
  local cols = vim.o.columns
  local cfg = {
    relative = "editor", row = mr - 1, col = mc + mw + 1, -- the list window sits one row lower and one column narrower than its frame
    width = math.max(20, math.min(cols - (mc + mw + 1) - 2, math.floor(cols * 0.6))), height = mh,
    style = "minimal", border = "rounded", focusable = false, zindex = 50,
  }
  if state.pwin and api.nvim_win_is_valid(state.pwin) then
    api.nvim_win_set_config(state.pwin, cfg)
    api.nvim_win_set_buf(state.pwin, target)
  else
    state.pwin = api.nvim_open_win(target, false, cfg)
  end
  local pw = state.pwin
  vim.w[pw].preview_winbar = true -- lets lua/saga_breadcrumb.lua draw its winbar in this float
  vim.wo[pw].number = true
  vim.wo[pw].relativenumber = false
  vim.wo[pw].wrap = false
  vim.wo[pw].cursorline = false
  vim.wo[pw].signcolumn = "no"
  vim.wo[pw].foldenable = false
  vim.wo[pw].winhighlight = "NormalFloat:Normal,FloatBorder:FloatBorder"
  vim.wo[pw].winbar = "%!v:lua.saga_breadcrumb()"
  -- show the place the buffer was left at, in the middle of the preview
  local mark = api.nvim_buf_get_mark(target, '"')
  local last = api.nvim_buf_line_count(target)
  local r = math.min(math.max(mark[1], 1), last)
  pcall(api.nvim_win_set_cursor, pw, { r, 0 })
  api.nvim_win_call(pw, function() vim.cmd("normal! zz") end)
end

local function setup_menu(buf)
  local win = vim.fn.bufwinid(buf)
  if win == -1 then return end
  state = { win = win, buf = buf, names = {} }
  -- line text -> buffer id, from the plugin's list as it was when the menu opened (the preview and the paste check use it)
  local marks = require("buffer_manager").marks
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  for i, l in ipairs(lines) do
    if marks[i] then state.names[l] = marks[i].buf_id end
  end

  -- list-only editing: every key that starts typing or rewrites text does nothing
  local nop = { "i", "I", "a", "A", "o", "O", "c", "C", "s", "S", "r", "R", "x", "X", "~", "J", "gJ", "gi", "gI", "gu", "gU", "g~", "<", ">", "=", "!", "&", ".", "<Del>", "<BS>" }
  for _, k in ipairs(nop) do
    vim.keymap.set("n", k, "<Nop>", { buffer = buf, nowait = true })
  end
  for _, k in ipairs({ "c", "C", "s", "S", "r", "R", "u", "U", "J", "<", ">", "=", "~", "x", "I", "A", "o", "O" }) do
    vim.keymap.set("x", k, "<Nop>", { buffer = buf, nowait = true })
  end
  api.nvim_create_autocmd({ "InsertEnter", "ModeChanged" }, {
    buffer = buf,
    callback = function()
      local m = vim.fn.mode()
      if m == "i" or m == "R" then vim.cmd("stopinsert") end
    end,
  })
  -- a line that is not an open buffer (pasted from another register) is taken out again
  api.nvim_create_autocmd("TextChanged", {
    buffer = buf,
    callback = function()
      local cur = api.nvim_buf_get_lines(buf, 0, -1, false)
      local keep, drop = {}, false
      for _, l in ipairs(cur) do
        if state.names[l] then keep[#keep + 1] = l else drop = true end
      end
      if drop then api.nvim_buf_set_lines(buf, 0, -1, false, keep) end
    end,
  })

  vim.keymap.set("n", "<Tab>", function() M.toggle_preview() end, { buffer = buf, nowait = true, desc = "Toggle the preview" })
  api.nvim_create_autocmd("CursorMoved", { buffer = buf, callback = function() show_preview() end })
  api.nvim_create_autocmd({ "BufWipeout", "BufHidden", "WinClosed" }, { buffer = buf, callback = close_preview })
  show_preview()
end

api.nvim_create_autocmd("FileType", {
  pattern = "buffer_manager",
  callback = function(ev) vim.schedule(function() setup_menu(ev.buf) end) end, -- the plugin fills the list right after setting the filetype
})

local function open()
  local mw, mh, h = size()
  local cfg = plugin_config()
  cfg.width, cfg.height, cfg.win_position = mw, mh, { h = h, v = 0.5 }
  require("buffer_manager.ui").toggle_quick_menu()
end

--- open / close the list (what C-b, SPC , and SPC b b call)
function M.toggle()
  local ui = require("buffer_manager.ui")
  if state.win and api.nvim_win_is_valid(state.win) then close_preview() return ui.toggle_quick_menu() end
  close_preview()
  open()
end

--- Tab inside the list: the preview on / off. Closing saves the list first, then it opens again on the same line.
function M.toggle_preview()
  local row = api.nvim_win_get_cursor(0)[1]
  preview_on = not preview_on
  close_preview()
  require("buffer_manager.ui").toggle_quick_menu() -- close (saves a reordering)
  vim.schedule(function()
    open()
    vim.schedule(function()
      if state.win and api.nvim_win_is_valid(state.win) then
        pcall(api.nvim_win_set_cursor, state.win, { math.min(row, api.nvim_buf_line_count(state.buf)), 0 })
        show_preview()
      end
    end)
  end)
end

return M

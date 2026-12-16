-- The language server state for the statusline, and SPC r l to restart the servers.
--   ts_ls            ready (dim)
--   ts_ls loading    starting up or indexing (yellow); gd may only reach the import line until it is done
--   ts_ls error      a request failed inside the server (red); it stays attached but broken, e.g. after `pnpm i`
--   lsp off          this buffer had a server and it is gone (red)
local M = {}
local busy, failed, wrapped = {}, {}, {} -- by client id: running progress tokens, the methods that failed

local function redraw() vim.schedule(function() pcall(require("lualine").refresh, { place = { "statusline" } }) end) end

-- an error that means the server itself broke, not a cancelled or unsupported request
local function broken(err)
  local msg = tostring(err.message)
  return err.code == -32603 or msg:find("Server Error", 1, true) ~= nil or msg:find("Debug Failure", 1, true) ~= nil
end

-- neovim has no event for a failed request, so look at every response on its way to the handler
local function watch(client)
  if wrapped[client.id] then return end
  wrapped[client.id] = true
  local request = client.request
  client.request = function(self, method, params, handler, bufnr)
    handler = handler or self:_resolve_handler(method)
    if not handler then return request(self, method, params, handler, bufnr) end
    return request(self, method, params, function(err, ...)
      local f = failed[self.id] or {}
      if err and broken(err) then
        f[method] = true
        failed[self.id] = f
        redraw()
      elseif not err and f[method] then -- the same request works again
        f[method] = nil
        redraw()
      end
      return handler(err, ...)
    end, bufnr)
  end
end

local function state(client)
  if failed[client.id] and next(failed[client.id]) then return "error" end
  if not client.initialized or (busy[client.id] and next(busy[client.id])) then return "loading" end
  return "ready"
end

local rank = { ready = 1, loading = 2, error = 3, off = 4 }
local colors = { ready = "#625b53", loading = "#e0d48e", error = "#f43753", off = "#f43753" }

local function collect()
  local parts, worst = {}, "ready"
  for _, c in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
    local s = state(c)
    if rank[s] > rank[worst] then worst = s end
    parts[#parts + 1] = s == "ready" and c.name or (c.name .. " " .. s)
  end
  if #parts == 0 then
    if not vim.b.lsp_expected then return "", "ready" end
    return "lsp off", "off"
  end
  return table.concat(parts, " "), worst
end

function M.status()
  local text, worst = collect()
  if text == "" then return "" end
  return "\u{f085} " .. text .. (rank[worst] >= rank.error and " (SPC r l)" or "")
end

function M.color()
  local _, worst = collect()
  return { fg = colors[worst] }
end

function M.restart()
  if #vim.lsp.get_clients({ bufnr = 0 }) == 0 then
    vim.cmd("doautocmd <nomodeline> FileType") -- nothing to restart: start the servers for this filetype again
  else
    vim.cmd("LspRestart!") -- nvim-lspconfig; "!" force-stops a server that no longer answers
  end
  vim.notify("Restarting language servers")
  redraw()
end

function M.setup()
  local group = vim.api.nvim_create_augroup("LspState", { clear = true })
  vim.api.nvim_create_autocmd("LspAttach", {
    group = group,
    callback = function(ev)
      local client = vim.lsp.get_client_by_id(ev.data.client_id)
      if client then watch(client) end
      vim.b[ev.buf].lsp_expected = true
      redraw()
    end,
  })
  vim.api.nvim_create_autocmd("LspDetach", { group = group, callback = redraw })
  vim.api.nvim_create_autocmd("LspProgress", {
    group = group,
    callback = function(ev)
      local id, p = ev.data.client_id, ev.data.params
      busy[id] = busy[id] or {}
      busy[id][p.token] = p.value.kind ~= "end" or nil
      redraw()
    end,
  })
  vim.keymap.set("n", "<leader>rl", M.restart, { desc = "Restart language servers" })
end

return M

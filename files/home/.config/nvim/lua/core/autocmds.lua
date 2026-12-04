local group = vim.api.nvim_create_augroup("CoreAutocmds", { clear = true })

-- Auto-reload buffers modified externally (e.g., by coding agents)
local watchers = {}

local function stop_watcher(bufnr)
  local handle = watchers[bufnr]
  if handle then
    pcall(handle.stop, handle)
    pcall(handle.close, handle)
    watchers[bufnr] = nil
  end
end

local function check_buffer(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  if vim.bo[bufnr].buftype ~= "" or vim.bo[bufnr].modified then
    return
  end
  vim.api.nvim_buf_call(bufnr, function()
    pcall(vim.cmd, "silent! checktime")
  end)
end

local function watch_buffer(bufnr)
  stop_watcher(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) or vim.bo[bufnr].buftype ~= "" then
    return
  end
  local path = vim.api.nvim_buf_get_name(bufnr)
  if path == "" or vim.fn.filereadable(path) == 0 then
    return
  end
  local handle = vim.uv.new_fs_event()
  if not handle then
    return
  end
  local ok = pcall(handle.start, handle, path, {}, vim.schedule_wrap(function(err)
    if err then
      return
    end
    check_buffer(bufnr)
    -- Re-attach watcher after atomic rename/replace saves
    if vim.api.nvim_buf_is_valid(bufnr) then
      watch_buffer(bufnr)
    end
  end))
  if ok then
    watchers[bufnr] = handle
  else
    pcall(handle.close, handle)
  end
end

vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter", "CursorHold", "CursorHoldI" }, {
  group = group,
  callback = function()
    if vim.fn.mode() ~= "c" then
      pcall(vim.cmd, "silent! checktime")
    end
  end,
})

vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost" }, {
  group = group,
  callback = function(args)
    watch_buffer(args.buf)
  end,
})

vim.api.nvim_create_autocmd({ "BufDelete", "BufWipeout" }, {
  group = group,
  callback = function(args)
    stop_watcher(args.buf)
  end,
})

-- Trim trailing whitespace on save (mirrors files.trimTrailingWhitespace)
vim.api.nvim_create_autocmd("BufWritePre", {
  group = group,
  callback = function(args)
    if vim.bo[args.buf].buftype ~= "" or not vim.bo[args.buf].modifiable then
      return
    end
    local view = vim.fn.winsaveview()
    pcall(vim.cmd, [[keeppatterns %s/\s\+$//e]])
    vim.fn.winrestview(view)
  end,
})

-- Enable bundled Tree-sitter highlighting when a parser exists
vim.api.nvim_create_autocmd("FileType", {
  group = group,
  callback = function(args)
    pcall(vim.treesitter.start, args.buf)
  end,
})

-- Restore last cursor position on file open
vim.api.nvim_create_autocmd("BufReadPost", {
  group = group,
  callback = function(args)
    local mark = vim.api.nvim_buf_get_mark(args.buf, '"')
    local line_count = vim.api.nvim_buf_line_count(args.buf)
    if mark[1] > 0 and mark[1] <= line_count then
      pcall(vim.api.nvim_win_set_cursor, 0, mark)
    end
  end,
})

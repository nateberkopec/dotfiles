local M = {}

local WRAP_COLUMN = 80
local spacer = { win = nil, buf = nil, guard = false }

local function is_spacer_win(win)
  return win ~= nil and spacer.win == win and vim.api.nvim_win_is_valid(win)
end

local function is_tree_win(win)
  if not vim.api.nvim_win_is_valid(win) then
    return false
  end
  local buf = vim.api.nvim_win_get_buf(win)
  return vim.bo[buf].filetype == "dotfiles_tree"
end

local function close_spacer()
  if spacer.win and vim.api.nvim_win_is_valid(spacer.win) then
    spacer.guard = true
    pcall(vim.api.nvim_win_close, spacer.win, true)
    spacer.guard = false
  end
  spacer.win = nil
end

local function content_windows()
  local wins = {}
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local cfg = vim.api.nvim_win_get_config(win)
    if cfg.relative == "" and not is_spacer_win(win) and not is_tree_win(win) then
      wins[#wins + 1] = win
    end
  end
  return wins
end

-- Soft-wrap markdown at column 80 by placing a non-editable right spacer
-- when a single markdown window is wider than 80 text columns.
local function sync_wrap_width()
  if spacer.guard then
    return
  end

  local wins = content_windows()
  if #wins ~= 1 then
    close_spacer()
    return
  end

  local win = wins[1]
  local buf = vim.api.nvim_win_get_buf(win)
  if vim.bo[buf].filetype ~= "markdown" then
    close_spacer()
    return
  end

  local info = vim.fn.getwininfo(win)[1]
  local textoff = info and info.textoff or 0
  local target_width = WRAP_COLUMN + textoff

  local total_width = vim.api.nvim_win_get_width(win)
  if is_spacer_win(spacer.win) then
    total_width = total_width + vim.api.nvim_win_get_width(spacer.win) + 1
  end

  local pad = total_width - target_width - 1
  if pad < 2 then
    close_spacer()
    return
  end

  spacer.guard = true
  local cur_win = vim.api.nvim_get_current_win()
  if not is_spacer_win(spacer.win) then
    if not spacer.buf or not vim.api.nvim_buf_is_valid(spacer.buf) then
      spacer.buf = vim.api.nvim_create_buf(false, true)
      vim.bo[spacer.buf].buftype = "nofile"
      vim.bo[spacer.buf].bufhidden = "hide"
      vim.bo[spacer.buf].swapfile = false
      vim.bo[spacer.buf].modifiable = false
      vim.bo[spacer.buf].filetype = "markdown_spacer"
    end
    vim.api.nvim_set_current_win(win)
    vim.cmd("rightbelow " .. pad .. "vsplit")
    spacer.win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_buf(spacer.win, spacer.buf)
    local wo = vim.wo[spacer.win]
    wo.number = false
    wo.relativenumber = false
    wo.signcolumn = "no"
    wo.colorcolumn = ""
    wo.cursorline = false
    wo.list = false
    wo.wrap = false
    wo.statusline = " "
    wo.winhighlight = "WinSeparator:Normal"
  else
    pcall(vim.api.nvim_win_set_width, spacer.win, pad)
  end
  if vim.api.nvim_win_is_valid(cur_win) and not is_spacer_win(cur_win) then
    vim.api.nvim_set_current_win(cur_win)
  else
    vim.api.nvim_set_current_win(win)
  end
  spacer.guard = false
end

function M.toggle_checkbox()
  local row = vim.api.nvim_win_get_cursor(0)[1]
  local line = vim.api.nvim_get_current_line()
  local updated, count = line:gsub("^(%s*[-*+]%s+)%[ %]", "%1[x]", 1)
  if count == 0 then
    updated, count = line:gsub("^(%s*[-*+]%s+)%[[xX]%]", "%1[ ]", 1)
  end
  if count > 0 then
    vim.api.nvim_buf_set_lines(0, row - 1, row, false, { updated })
  end
end

function M.follow_link()
  local line = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2] + 1

  -- Find markdown link [label](target) containing cursor
  local init = 1
  while true do
    local s, e, target = line:find("%[[^%]]*%]%(([^%)]+)%)", init)
    if not s then
      break
    end
    if col >= s and col <= e then
      target = vim.trim(target)
      if target:match("^https?://") then
        vim.ui.open(target)
        return
      end
      local clean = target:gsub("#.*$", "")
      if clean ~= "" then
        local base = vim.fs.dirname(vim.api.nvim_buf_get_name(0))
        local full = vim.fs.normalize(base .. "/" .. clean)
        if vim.fn.filereadable(full) == 1 then
          vim.cmd("edit " .. vim.fn.fnameescape(full))
          return
        end
      end
      return
    end
    init = e + 1
  end

  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<CR>", true, false, true), "n", false)
end

function M.setup()
  local group = vim.api.nvim_create_augroup("DotfilesMarkdown", { clear = true })

  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "markdown",
    callback = function(args)
      local wo = vim.wo
      wo.wrap = true
      wo.linebreak = true
      wo.breakindent = true
      wo.colorcolumn = ""
      wo.conceallevel = 0

      vim.keymap.set("n", "<leader>x", M.toggle_checkbox, { buffer = args.buf, desc = "Toggle markdown checkbox" })
      vim.keymap.set("n", "<CR>", M.follow_link, { buffer = args.buf, desc = "Follow markdown link" })

      vim.schedule(sync_wrap_width)
    end,
  })

  vim.api.nvim_create_autocmd({ "BufWinEnter", "WinClosed", "VimResized", "WinNew" }, {
    group = group,
    callback = function()
      vim.schedule(sync_wrap_width)
    end,
  })

  vim.api.nvim_create_autocmd("WinEnter", {
    group = group,
    callback = function()
      if is_spacer_win(vim.api.nvim_get_current_win()) then
        local wins = content_windows()
        if #wins == 0 then
          vim.cmd("quit")
        else
          vim.api.nvim_set_current_win(wins[1])
        end
      end
    end,
  })
end

return M

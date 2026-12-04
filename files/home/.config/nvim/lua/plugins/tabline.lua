local M = {}

local function is_file_buf(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) or not vim.bo[bufnr].buflisted then
    return false
  end
  if vim.bo[bufnr].buftype ~= "" then
    return false
  end
  return vim.api.nvim_buf_get_name(bufnr) ~= ""
end

local function listed_file_bufs()
  local bufs = {}
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if is_file_buf(bufnr) then
      bufs[#bufs + 1] = bufnr
    end
  end
  return bufs
end

local function find_edit_win()
  local cur = vim.api.nvim_get_current_win()
  local cur_buf = vim.api.nvim_win_get_buf(cur)
  if vim.bo[cur_buf].filetype ~= "dotfiles_tree" and vim.bo[cur_buf].filetype ~= "markdown_spacer" then
    return cur
  end
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local buf = vim.api.nvim_win_get_buf(win)
    local ft = vim.bo[buf].filetype
    if ft ~= "dotfiles_tree" and ft ~= "markdown_spacer" then
      return win
    end
  end
  return nil
end

function M.switch_to(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  local win = find_edit_win()
  if win then
    vim.api.nvim_set_current_win(win)
    vim.api.nvim_win_set_buf(win, bufnr)
  else
    vim.cmd("rightbelow vsplit")
    vim.api.nvim_win_set_buf(0, bufnr)
  end
end

function M.close_buf(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  local others = {}
  for _, b in ipairs(listed_file_bufs()) do
    if b ~= bufnr then
      others[#others + 1] = b
    end
  end

  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_buf(win) == bufnr then
      if #others > 0 then
        vim.api.nvim_win_set_buf(win, others[#others])
      else
        vim.api.nvim_win_call(win, function()
          vim.cmd("enew")
        end)
      end
    end
  end

  pcall(vim.api.nvim_buf_delete, bufnr, { force = false })
end

function M.render()
  local bufs = listed_file_bufs()
  if #bufs == 0 then
    return ""
  end

  local active_win = find_edit_win()
  local active_buf = active_win and vim.api.nvim_win_get_buf(active_win) or vim.api.nvim_get_current_buf()

  local parts = {}
  for _, bufnr in ipairs(bufs) do
    local hl = bufnr == active_buf and "%#TabLineSel#" or "%#TabLine#"
    local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(bufnr), ":t")
    local mod = vim.bo[bufnr].modified and " •" or ""
    parts[#parts + 1] = string.format(
      "%s%%%d@v:lua.DotfilesTabClick@ %s%s %%X%%%d@v:lua.DotfilesTabClose@× %%X",
      hl,
      bufnr,
      name,
      mod,
      bufnr
    )
  end

  return table.concat(parts, "%#TabLineFill#│") .. "%#TabLineFill#"
end

function M.setup()
  _G.DotfilesTabline = M.render
  _G.DotfilesTabClick = function(bufnr, _clicks, button)
    if button == "m" then
      M.close_buf(bufnr)
    else
      M.switch_to(bufnr)
    end
  end
  _G.DotfilesTabClose = function(bufnr)
    M.close_buf(bufnr)
  end

  vim.opt.showtabline = 2
  vim.opt.tabline = "%!v:lua.DotfilesTabline()"

  vim.keymap.set("n", "]b", "<cmd>bnext<CR>", { desc = "Next open file" })
  vim.keymap.set("n", "[b", "<cmd>bprevious<CR>", { desc = "Previous open file" })
end

return M

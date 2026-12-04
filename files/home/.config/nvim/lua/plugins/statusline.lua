local M = {}

local branch_cache = {}

local mode_names = {
  n = "NORMAL",
  i = "INSERT",
  v = "VISUAL",
  V = "V-LINE",
  ["\22"] = "V-BLOCK",
  c = "COMMAND",
  R = "REPLACE",
  t = "TERMINAL",
}

local function format_number(n)
  local s = tostring(n)
  local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
  return formatted
end

local function refresh_branch(dir)
  if not dir or dir == "" then
    return
  end
  vim.system({ "git", "-C", dir, "branch", "--show-current" }, { text = true }, function(res)
    vim.schedule(function()
      branch_cache[dir] = res.code == 0 and vim.trim(res.stdout) or ""
      vim.cmd("redrawstatus")
    end)
  end)
end

local function current_branch()
  local path = vim.api.nvim_buf_get_name(0)
  local dir = path ~= "" and vim.fs.dirname(path) or vim.fn.getcwd()
  if branch_cache[dir] == nil then
    branch_cache[dir] = ""
    refresh_branch(dir)
  end
  return branch_cache[dir]
end

local function word_count_segment()
  local ft = vim.bo.filetype
  if ft ~= "markdown" and ft ~= "text" then
    return ""
  end
  local wc = vim.fn.wordcount()
  local count = wc.visual_words or wc.words or 0
  local label = count == 1 and "word" or "words"
  return string.format(" %s %s │", format_number(count), label)
end

function M.render()
  local mode = mode_names[vim.fn.mode()] or vim.fn.mode():upper()
  local name = vim.fn.expand("%:.")
  if name == "" then
    name = "[No Name]"
  end

  local flags = ""
  if vim.bo.modified then
    flags = flags .. " [+]"
  end
  if vim.bo.readonly or not vim.bo.modifiable then
    flags = flags .. " [RO]"
  end

  local branch = current_branch()
  local branch_seg = branch ~= "" and (" ⎇ " .. branch .. " │") or ""
  local wc_seg = word_count_segment()
  local ft = vim.bo.filetype ~= "" and (" " .. vim.bo.filetype .. " │") or ""

  return string.format(" %s │ %s%s%%=%s%s%s %%l:%%c %%p%%%% ", mode, name, flags, wc_seg, branch_seg, ft)
end

function M.setup()
  _G.DotfilesStatusline = M.render
  vim.opt.statusline = "%!v:lua.DotfilesStatusline()"

  local group = vim.api.nvim_create_augroup("DotfilesStatusline", { clear = true })
  vim.api.nvim_create_autocmd({ "BufEnter", "FocusGained", "DirChanged" }, {
    group = group,
    callback = function()
      local path = vim.api.nvim_buf_get_name(0)
      local dir = path ~= "" and vim.fs.dirname(path) or vim.fn.getcwd()
      refresh_branch(dir)
    end,
  })
end

return M

local M = {}

local ns = vim.api.nvim_create_namespace("dotfiles_gitsigns")
local cache = {}

local function setup_highlights()
  vim.api.nvim_set_hl(0, "GitSignAdd", { link = "DiagnosticOk", default = true })
  vim.api.nvim_set_hl(0, "GitSignChange", { link = "DiagnosticWarn", default = true })
  vim.api.nvim_set_hl(0, "GitSignDelete", { link = "DiagnosticError", default = true })
end

function M._compute_signs(base_text, current_text)
  local signs = {}
  if base_text == nil then
    return signs
  end

  local hunks = vim.diff(base_text, current_text, { result_type = "indices" })
  for _, hunk in ipairs(hunks) do
    local _, count_a, start_b, count_b = hunk[1], hunk[2], hunk[3], hunk[4]
    if count_b == 0 then
      local line = math.max(1, start_b)
      signs[#signs + 1] = { line = line, kind = "delete" }
    elseif count_a == 0 then
      for l = start_b, start_b + count_b - 1 do
        signs[#signs + 1] = { line = l, kind = "add" }
      end
    else
      for l = start_b, start_b + count_b - 1 do
        signs[#signs + 1] = { line = l, kind = "change" }
      end
    end
  end

  return signs
end

local sign_style = {
  add = { text = "▎", hl = "GitSignAdd" },
  change = { text = "▎", hl = "GitSignChange" },
  delete = { text = "▁", hl = "GitSignDelete" },
}

local function render_signs(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  vim.api.nvim_buf_clear_namespace(bufnr, ns, 0, -1)

  local entry = cache[bufnr]
  if not entry or entry.base == nil then
    return
  end

  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local current = table.concat(lines, "\n") .. "\n"
  local signs = M._compute_signs(entry.base, current)
  entry.signs = signs

  local max_line = math.max(1, #lines)
  for _, s in ipairs(signs) do
    local row = math.min(s.line, max_line) - 1
    local style = sign_style[s.kind]
    pcall(vim.api.nvim_buf_set_extmark, bufnr, ns, row, 0, {
      sign_text = style.text,
      sign_hl_group = style.hl,
      priority = 6,
    })
  end
end

local function refresh_base(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) or vim.bo[bufnr].buftype ~= "" then
    return
  end
  local path = vim.api.nvim_buf_get_name(bufnr)
  if path == "" or vim.fn.filereadable(path) == 0 then
    cache[bufnr] = nil
    vim.api.nvim_buf_clear_namespace(bufnr, ns, 0, -1)
    return
  end

  local dir = vim.fs.dirname(path)
  vim.system({ "git", "-C", dir, "rev-parse", "--show-toplevel" }, { text = true }, function(top_res)
    if top_res.code ~= 0 then
      vim.schedule(function()
        cache[bufnr] = nil
        if vim.api.nvim_buf_is_valid(bufnr) then
          vim.api.nvim_buf_clear_namespace(bufnr, ns, 0, -1)
        end
      end)
      return
    end

    local root = vim.trim(top_res.stdout)
    local real_root = vim.uv.fs_realpath(root) or root
    local real_path = vim.uv.fs_realpath(path) or path
    local rel = real_path:sub(#real_root + 2)
    if rel == "" then
      return
    end

    vim.system({ "git", "-C", real_root, "show", "HEAD:" .. rel }, { text = false }, function(show_res)
      vim.schedule(function()
        if not vim.api.nvim_buf_is_valid(bufnr) then
          return
        end
        if show_res.code == 0 then
          cache[bufnr] = { base = show_res.stdout or "", signs = {} }
        else
          -- Untracked or newly added file: mark all lines as added
          cache[bufnr] = { base = "", signs = {} }
        end
        render_signs(bufnr)
      end)
    end)
  end)
end

local function jump_hunk(direction)
  local bufnr = vim.api.nvim_get_current_buf()
  local entry = cache[bufnr]
  if not entry or not entry.signs or #entry.signs == 0 then
    return
  end

  local cur = vim.api.nvim_win_get_cursor(0)[1]
  -- Group contiguous sign lines into hunk starts
  local starts = {}
  local prev = -2
  for _, s in ipairs(entry.signs) do
    if s.line > prev + 1 then
      starts[#starts + 1] = s.line
    end
    prev = s.line
  end

  if direction > 0 then
    for _, line in ipairs(starts) do
      if line > cur then
        vim.api.nvim_win_set_cursor(0, { line, 0 })
        return
      end
    end
    vim.api.nvim_win_set_cursor(0, { starts[1], 0 })
  else
    for i = #starts, 1, -1 do
      if starts[i] < cur then
        vim.api.nvim_win_set_cursor(0, { starts[i], 0 })
        return
      end
    end
    vim.api.nvim_win_set_cursor(0, { starts[#starts], 0 })
  end
end

function M.setup()
  setup_highlights()

  local group = vim.api.nvim_create_augroup("DotfilesGitSigns", { clear = true })

  vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost", "FocusGained" }, {
    group = group,
    callback = function(args)
      refresh_base(args.buf)
    end,
  })

  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    group = group,
    callback = function(args)
      if cache[args.buf] then
        render_signs(args.buf)
      end
    end,
  })

  vim.api.nvim_create_autocmd({ "BufDelete", "BufWipeout" }, {
    group = group,
    callback = function(args)
      cache[args.buf] = nil
    end,
  })

  vim.keymap.set("n", "]c", function() jump_hunk(1) end, { desc = "Next git change" })
  vim.keymap.set("n", "[c", function() jump_hunk(-1) end, { desc = "Previous git change" })
end

return M

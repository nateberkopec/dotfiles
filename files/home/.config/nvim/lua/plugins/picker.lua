local M = {}

local function project_root()
  local buf = vim.api.nvim_buf_get_name(0)
  local base = buf ~= "" and buf or vim.fn.getcwd()
  local git_root = vim.fs.root(base, ".git")
  return git_root or vim.fn.getcwd()
end

local function find_edit_win()
  local cur = vim.api.nvim_get_current_win()
  local cur_ft = vim.bo[vim.api.nvim_win_get_buf(cur)].filetype
  if cur_ft ~= "dotfiles_tree" and cur_ft ~= "markdown_spacer" then
    return cur
  end
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local ft = vim.bo[vim.api.nvim_win_get_buf(win)].filetype
    if ft ~= "dotfiles_tree" and ft ~= "markdown_spacer" then
      return win
    end
  end
  return nil
end

function M._parse_grep_line(line)
  if not line or line == "" then
    return nil
  end
  local path, lnum, col = line:match("^([^:]+):(%d+):(%d+):")
  if not path then
    return nil
  end
  return path, tonumber(lnum), tonumber(col)
end

local function open_target(root, path, lnum, col, target_win)
  local full = path:sub(1, 1) == "/" and path or (root .. "/" .. path)
  if target_win and vim.api.nvim_win_is_valid(target_win) then
    vim.api.nvim_set_current_win(target_win)
  end
  vim.cmd("edit " .. vim.fn.fnameescape(full))
  if lnum then
    local line_count = vim.api.nvim_buf_line_count(0)
    local row = math.max(1, math.min(lnum, line_count))
    local c = math.max(0, (col or 1) - 1)
    pcall(vim.api.nvim_win_set_cursor, 0, { row, c })
    vim.cmd("normal! zz")
  end
end

local function run_picker(title, shell_cmd, on_select)
  local root = project_root()
  local target_win = find_edit_win()
  local out_file = vim.fn.tempname()

  local width = math.max(40, math.floor(vim.o.columns * 0.85))
  local height = math.max(12, math.floor(vim.o.lines * 0.8))
  local row = math.max(1, math.floor((vim.o.lines - height) / 2) - 1)
  local col = math.max(0, math.floor((vim.o.columns - width) / 2))

  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false

  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = row,
    col = col,
    style = "minimal",
    border = "rounded",
    title = " " .. title .. " ",
    title_pos = "center",
  })

  local cmd = shell_cmd .. " > " .. vim.fn.shellescape(out_file)
  vim.fn.jobstart({ "sh", "-c", cmd }, {
    term = true,
    cwd = root,
    env = { SHELL = "/bin/sh" },
    on_exit = function()
      vim.schedule(function()
        if vim.api.nvim_win_is_valid(win) then
          vim.api.nvim_win_close(win, true)
        end
        if vim.api.nvim_buf_is_valid(buf) then
          pcall(vim.api.nvim_buf_delete, buf, { force = true })
        end
        local selection = nil
        if vim.fn.filereadable(out_file) == 1 then
          local lines = vim.fn.readfile(out_file)
          selection = lines[1]
        end
        pcall(vim.uv.fs_unlink, out_file)
        if selection and selection ~= "" then
          on_select(root, selection, target_win)
        end
      end)
    end,
  })

  vim.cmd("startinsert")
end

function M.find_files()
  if vim.fn.executable("fzf") ~= 1 or vim.fn.executable("fd") ~= 1 then
    vim.notify("FindFiles requires fzf and fd", vim.log.levels.ERROR)
    return
  end

  local preview = ""
  if vim.fn.executable("bat") == 1 then
    preview = " --preview 'bat --color=always --style=numbers --line-range=:200 -- {}' --preview-window 'right,55%,border-left'"
  end

  local cmd = "fd --type f --hidden --follow --exclude .git | fzf --layout=reverse --height=100%" .. preview
  run_picker("Find Files", cmd, function(root, selection, target_win)
    open_target(root, selection, nil, nil, target_win)
  end)
end

function M.live_grep()
  if vim.fn.executable("fzf") ~= 1 or vim.fn.executable("rg") ~= 1 then
    vim.notify("LiveGrep requires fzf and rg", vim.log.levels.ERROR)
    return
  end

  local rg_prefix = "rg --column --line-number --no-heading --color=always --smart-case --hidden --glob '!.git' -- "
  local preview = ""
  if vim.fn.executable("bat") == 1 then
    preview = " --preview 'bat --color=always --style=numbers --highlight-line {2} -- {1}' --preview-window 'right,55%,border-left,+{2}-/2'"
  end

  local reload = "if [ -n {q} ]; then " .. rg_prefix .. "{q} || true; fi"
  local cmd = table.concat({
    "fzf --disabled --ansi --layout=reverse --height=100% --delimiter :",
    " --bind " .. vim.fn.shellescape("change:reload:" .. reload),
    preview,
  })

  run_picker("Live Grep", cmd, function(root, selection, target_win)
    local path, lnum, col = M._parse_grep_line(selection)
    if path then
      open_target(root, path, lnum, col, target_win)
    end
  end)
end

function M.setup()
  vim.api.nvim_create_user_command("FindFiles", M.find_files, { desc = "Fuzzy find files" })
  vim.api.nvim_create_user_command("LiveGrep", M.live_grep, { desc = "Search project with ripgrep" })

  vim.keymap.set({ "n", "i" }, "<D-p>", M.find_files, { desc = "Fuzzy find files" })
  vim.keymap.set("n", "<leader>f", M.find_files, { desc = "Fuzzy find files" })
  vim.keymap.set({ "n", "i" }, "<D-S-f>", M.live_grep, { desc = "Search project with ripgrep" })
  vim.keymap.set("n", "<leader>/", M.live_grep, { desc = "Search project with ripgrep" })
end

return M

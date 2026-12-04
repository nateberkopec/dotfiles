local M = {}

local ns = vim.api.nvim_create_namespace("dotfiles_tree")

local state = {
  root = nil,
  buf = nil,
  win = nil,
  width = 24,
  expanded = {},
  nodes = {},
  query = "",
  match_pos = 1,
  show_hidden = true,
  show_ignored = true,
  git_root = nil,
  git_status = {},
  git_ignored = {},
  git_dir_dirty = {},
  refresh_timer = nil,
}

local function normalize(path)
  local real = vim.uv.fs_realpath(path) or vim.fs.normalize(path)
  return (real:gsub("/$", ""))
end

local function setup_highlights()
  vim.api.nvim_set_hl(0, "TreeRoot", { link = "Title", default = true })
  vim.api.nvim_set_hl(0, "TreeDir", { link = "Directory", default = true })
  vim.api.nvim_set_hl(0, "TreeFile", { link = "Normal", default = true })
  vim.api.nvim_set_hl(0, "TreeGitModified", { link = "DiagnosticWarn", default = true })
  vim.api.nvim_set_hl(0, "TreeGitAdded", { link = "DiagnosticOk", default = true })
  vim.api.nvim_set_hl(0, "TreeGitUntracked", { link = "DiagnosticInfo", default = true })
  vim.api.nvim_set_hl(0, "TreeGitDeleted", { link = "DiagnosticError", default = true })
  vim.api.nvim_set_hl(0, "TreeGitIgnored", { link = "Comment", default = true })
  vim.api.nvim_set_hl(0, "TreeActiveFile", { link = "Statement", default = true })
end

local function is_tree_win(win)
  return win and vim.api.nvim_win_is_valid(win) and state.win == win
end

local function is_open()
  return state.win ~= nil and vim.api.nvim_win_is_valid(state.win) and state.buf ~= nil and vim.api.nvim_buf_is_valid(state.buf)
end

local function status_badge(code)
  if not code then
    return nil, nil
  end
  if code == "??" then
    return "?", "TreeGitUntracked"
  end
  if code == "!!" then
    return nil, "TreeGitIgnored"
  end
  local x = code:sub(1, 1)
  local y = code:sub(2, 2)
  if x == "D" or y == "D" then
    return "D", "TreeGitDeleted"
  end
  if x == "A" or y == "A" then
    return "A", "TreeGitAdded"
  end
  if x == "R" or y == "R" then
    return "R", "TreeGitModified"
  end
  if x == "M" or y == "M" or x == "U" or y == "U" then
    return "M", "TreeGitModified"
  end
  return "M", "TreeGitModified"
end

local function mark_parent_dirs(full_path, root)
  local dir = vim.fs.dirname(full_path)
  while dir and #dir >= #root and dir:sub(1, #root) == root do
    state.git_dir_dirty[dir] = true
    if dir == root then
      break
    end
    local parent = vim.fs.dirname(dir)
    if parent == dir then
      break
    end
    dir = parent
  end
end

function M._parse_git_status(stdout, git_root)
  local statuses = {}
  local ignored = {}
  local dirty_dirs = {}
  local root = normalize(git_root)

  local entries = vim.split(stdout or "", "\0", { plain = true })
  local i = 1
  while i <= #entries do
    local entry = entries[i]
    if #entry >= 4 then
      local code = entry:sub(1, 2)
      local rel = entry:sub(4)
      local full = normalize(root .. "/" .. rel)
      if code == "!!" then
        ignored[full] = true
      else
        statuses[full] = code
        local dir = vim.fs.dirname(full)
        while dir and #dir >= #root and dir:sub(1, #root) == root do
          dirty_dirs[dir] = true
          if dir == root then
            break
          end
          local parent = vim.fs.dirname(dir)
          if parent == dir then
            break
          end
          dir = parent
        end
      end
      if code:sub(1, 1) == "R" or code:sub(1, 1) == "C" then
        i = i + 1
      end
    end
    i = i + 1
  end

  return statuses, ignored, dirty_dirs
end

local function is_ignored(path)
  if state.git_ignored[path] then
    return true
  end
  if not state.git_root then
    return false
  end
  local dir = vim.fs.dirname(path)
  while dir and #dir >= #state.git_root and dir:sub(1, #state.git_root) == state.git_root do
    if state.git_ignored[dir] then
      return true
    end
    if dir == state.git_root then
      break
    end
    local parent = vim.fs.dirname(dir)
    if parent == dir then
      break
    end
    dir = parent
  end
  return false
end

local function collect_nodes(dir, depth, out)
  local items = {}
  for name, ftype in vim.fs.dir(dir) do
    if name ~= ".git" then
      local hidden = name:sub(1, 1) == "."
      local full = dir .. "/" .. name
      local ignored = is_ignored(full)
      if (state.show_hidden or not hidden) and (state.show_ignored or not ignored) then
        local is_dir = ftype == "directory"
        if ftype == "link" then
          local stat = vim.uv.fs_stat(full)
          is_dir = stat ~= nil and stat.type == "directory"
        end
        items[#items + 1] = {
          name = name,
          path = full,
          is_dir = is_dir,
          depth = depth,
          ignored = ignored,
        }
      end
    end
  end

  table.sort(items, function(a, b)
    if a.is_dir ~= b.is_dir then
      return a.is_dir
    end
    return a.name:lower() < b.name:lower()
  end)

  for _, item in ipairs(items) do
    out[#out + 1] = item
    if item.is_dir and state.expanded[item.path] then
      collect_nodes(item.path, depth + 1, out)
    end
  end
end

local function active_file_path()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if not is_tree_win(win) then
      local buf = vim.api.nvim_win_get_buf(win)
      local name = vim.api.nvim_buf_get_name(buf)
      if name ~= "" and vim.bo[buf].buftype == "" then
        return normalize(name)
      end
    end
  end
  return nil
end

local function render()
  if not is_open() then
    return
  end

  local nodes = {
    {
      name = vim.fn.fnamemodify(state.root, ":t") .. "/",
      path = state.root,
      is_dir = true,
      is_root = true,
      depth = 0,
    },
  }
  collect_nodes(state.root, 1, nodes)
  state.nodes = nodes

  local current_file = active_file_path()
  local lines = {}
  local highlights = {}

  for idx, node in ipairs(nodes) do
    local line
    local hl_group
    local badge, badge_hl

    if node.is_root then
      line = " " .. node.name
      hl_group = "TreeRoot"
    else
      local indent = string.rep("  ", node.depth - 1)
      local icon = node.is_dir and (state.expanded[node.path] and "▾ " or "▸ ") or "  "
      line = " " .. indent .. icon .. node.name .. (node.is_dir and "/" or "")

      if node.ignored then
        hl_group = "TreeGitIgnored"
      elseif node.is_dir then
        hl_group = "TreeDir"
        if state.git_dir_dirty[node.path] then
          badge = "•"
          badge_hl = "TreeGitModified"
        end
      else
        local code = state.git_status[node.path]
        badge, badge_hl = status_badge(code)
        if node.path == current_file then
          hl_group = "TreeActiveFile"
        elseif badge_hl then
          hl_group = badge_hl
        else
          hl_group = "TreeFile"
        end
      end
    end

    lines[idx] = line
    highlights[idx] = { hl_group = hl_group, badge = badge, badge_hl = badge_hl }
  end

  local cursor = vim.api.nvim_win_get_cursor(state.win)
  vim.bo[state.buf].modifiable = true
  vim.api.nvim_buf_set_lines(state.buf, 0, -1, false, lines)
  vim.bo[state.buf].modifiable = false

  vim.api.nvim_buf_clear_namespace(state.buf, ns, 0, -1)
  for idx, meta in ipairs(highlights) do
    local row = idx - 1
    if meta.hl_group then
      vim.api.nvim_buf_set_extmark(state.buf, ns, row, 0, {
        end_col = #lines[idx],
        hl_group = meta.hl_group,
      })
    end
    if meta.badge then
      vim.api.nvim_buf_set_extmark(state.buf, ns, row, 0, {
        virt_text = { { " " .. meta.badge, meta.badge_hl } },
        virt_text_pos = "right_align",
      })
    end
  end

  local max_row = math.max(1, #lines)
  pcall(vim.api.nvim_win_set_cursor, state.win, { math.min(cursor[1], max_row), 0 })
end

local function refresh_git(callback)
  if not state.root then
    if callback then
      callback()
    end
    return
  end

  vim.system({ "git", "-C", state.root, "rev-parse", "--show-toplevel" }, { text = true }, function(res)
    if res.code ~= 0 then
      vim.schedule(function()
        state.git_root = nil
        state.git_status = {}
        state.git_ignored = {}
        state.git_dir_dirty = {}
        render()
        if callback then
          callback()
        end
      end)
      return
    end

    local git_root = normalize(vim.trim(res.stdout))
    vim.system(
      { "git", "-C", git_root, "status", "--porcelain=v1", "-z", "-uall", "--ignored=matching" },
      { text = false },
      function(status_res)
        vim.schedule(function()
          state.git_root = git_root
          if status_res.code == 0 then
            local statuses, ignored, dirty_dirs = M._parse_git_status(status_res.stdout, git_root)
            state.git_status = statuses
            state.git_ignored = ignored
            state.git_dir_dirty = dirty_dirs
          end
          render()
          if callback then
            callback()
          end
        end)
      end
    )
  end)
end

local function schedule_refresh()
  if not is_open() then
    return
  end
  if state.refresh_timer then
    state.refresh_timer:stop()
    state.refresh_timer:close()
    state.refresh_timer = nil
  end
  local timer = vim.uv.new_timer()
  state.refresh_timer = timer
  timer:start(120, 0, vim.schedule_wrap(function()
    if state.refresh_timer == timer then
      state.refresh_timer = nil
    end
    pcall(timer.stop, timer)
    pcall(timer.close, timer)
    refresh_git()
  end))
end

local function find_edit_win()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if not is_tree_win(win) then
      local buf = vim.api.nvim_win_get_buf(win)
      if vim.bo[buf].buftype == "" then
        return win
      end
    end
  end
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if not is_tree_win(win) then
      return win
    end
  end
  return nil
end

local function open_file(path, split_cmd)
  local target_win = find_edit_win()
  if target_win then
    vim.api.nvim_set_current_win(target_win)
    if split_cmd then
      vim.cmd(split_cmd .. " " .. vim.fn.fnameescape(path))
    else
      vim.cmd("edit " .. vim.fn.fnameescape(path))
    end
  else
    vim.cmd("rightbelow vsplit " .. vim.fn.fnameescape(path))
  end
  render()
end

local function node_at_cursor()
  if not is_open() then
    return nil
  end
  local row = vim.api.nvim_win_get_cursor(state.win)[1]
  return state.nodes[row]
end

local function activate_node(split_cmd)
  local node = node_at_cursor()
  if not node or node.is_root then
    return
  end
  if node.is_dir then
    state.expanded[node.path] = not state.expanded[node.path]
    render()
  else
    open_file(node.path, split_cmd)
  end
end

local function handle_click()
  local mouse = vim.fn.getmousepos()
  if mouse.winid ~= state.win or mouse.line < 1 then
    return
  end
  vim.api.nvim_set_current_win(state.win)
  pcall(vim.api.nvim_win_set_cursor, state.win, { mouse.line, 0 })
  activate_node()
end

local function collapse_or_parent()
  local node = node_at_cursor()
  if not node or node.is_root then
    return
  end
  if node.is_dir and state.expanded[node.path] then
    state.expanded[node.path] = nil
    render()
    return
  end
  local parent = vim.fs.dirname(node.path)
  for idx, item in ipairs(state.nodes) do
    if item.path == parent then
      vim.api.nvim_win_set_cursor(state.win, { idx, 0 })
      return
    end
  end
end

local function target_dir_for_node(node)
  if not node then
    return state.root
  end
  return node.is_dir and node.path or vim.fs.dirname(node.path)
end

local function create_entry()
  local dir = target_dir_for_node(node_at_cursor())
  vim.ui.input({ prompt = "New file or dir/ in " .. vim.fn.fnamemodify(dir, ":~:.") .. ": " }, function(input)
    if not input or vim.trim(input) == "" then
      return
    end
    local target = dir .. "/" .. input
    if input:sub(-1) == "/" then
      vim.fn.mkdir(target, "p")
    else
      vim.fn.mkdir(vim.fs.dirname(target), "p")
      local fd = assert(vim.uv.fs_open(target, "a", 420))
      vim.uv.fs_close(fd)
    end
    state.expanded[dir] = true
    refresh_git()
  end)
end

local function rename_entry()
  local node = node_at_cursor()
  if not node or node.is_root then
    return
  end
  vim.ui.input({ prompt = "Rename to: ", default = node.name }, function(input)
    if not input or vim.trim(input) == "" or input == node.name then
      return
    end
    local dest = vim.fs.dirname(node.path) .. "/" .. input
    local ok, err = vim.uv.fs_rename(node.path, dest)
    if not ok then
      vim.notify("Rename failed: " .. tostring(err), vim.log.levels.ERROR)
      return
    end
    refresh_git()
  end)
end

local function delete_entry()
  local node = node_at_cursor()
  if not node or node.is_root then
    return
  end
  local choice = vim.fn.confirm("Delete " .. node.name .. "?", "&Yes\n&No", 2)
  if choice ~= 1 then
    return
  end
  vim.fn.delete(node.path, "rf")
  refresh_git()
end

function M._find_matches(nodes, query)
  local q = (query or ""):lower()
  if q == "" then
    return {}
  end
  local prefix = {}
  local substr = {}
  for idx, node in ipairs(nodes) do
    if not node.is_root then
      local name = node.name:lower()
      local pos = name:find(q, 1, true)
      if pos == 1 then
        prefix[#prefix + 1] = idx
      elseif pos then
        substr[#substr + 1] = idx
      end
    end
  end
  for _, idx in ipairs(substr) do
    prefix[#prefix + 1] = idx
  end
  return prefix
end

local function update_query_winbar(matches)
  if not is_open() then
    return
  end
  if state.query == "" then
    vim.wo[state.win].winbar = ""
    return
  end
  local suffix = #matches > 0 and string.format(" (%d/%d)", state.match_pos, #matches) or " (no match)"
  vim.wo[state.win].winbar = " / " .. state.query .. suffix
end

local function clear_query()
  state.query = ""
  state.match_pos = 1
  update_query_winbar({})
end

local function apply_query()
  local matches = M._find_matches(state.nodes, state.query)
  if #matches > 0 then
    state.match_pos = ((state.match_pos - 1) % #matches) + 1
    pcall(vim.api.nvim_win_set_cursor, state.win, { matches[state.match_pos], 0 })
  end
  update_query_winbar(matches)
end

local function append_query(ch)
  state.query = state.query .. ch
  state.match_pos = 1
  apply_query()
end

local function backspace_query()
  if state.query == "" then
    return
  end
  state.query = state.query:sub(1, -2)
  state.match_pos = 1
  apply_query()
end

local function cycle_match(delta)
  if state.query == "" then
    return
  end
  state.match_pos = state.match_pos + delta
  apply_query()
end

local function bind_tree_keys(buf)
  local opts = { buffer = buf, silent = true, nowait = true }
  vim.keymap.set("n", "<LeftMouse>", function()
    clear_query()
    handle_click()
  end, opts)
  vim.keymap.set("n", "<2-LeftMouse>", function()
    clear_query()
    handle_click()
  end, opts)
  vim.keymap.set("n", "<CR>", function()
    clear_query()
    activate_node()
  end, opts)
  vim.keymap.set("n", "<Right>", function()
    clear_query()
    activate_node()
  end, opts)
  vim.keymap.set("n", "<Left>", function()
    clear_query()
    collapse_or_parent()
  end, opts)
  vim.keymap.set("n", "<S-Left>", function()
    clear_query()
    state.expanded = {}
    render()
  end, opts)
  vim.keymap.set("n", "<Esc>", clear_query, opts)
  vim.keymap.set("n", "<BS>", backspace_query, opts)
  vim.keymap.set("n", "<Tab>", function() cycle_match(1) end, opts)
  vim.keymap.set("n", "<S-Tab>", function() cycle_match(-1) end, opts)
  vim.keymap.set("n", "<C-n>", function()
    clear_query()
    create_entry()
  end, opts)
  vim.keymap.set("n", "<C-r>", function()
    clear_query()
    rename_entry()
  end, opts)
  vim.keymap.set("n", "<C-d>", function()
    clear_query()
    delete_entry()
  end, opts)
  vim.keymap.set("n", "<C-y>", function()
    local node = node_at_cursor()
    if not node then
      return
    end
    local rel = vim.fn.fnamemodify(node.path, ":.")
    vim.fn.setreg("+", rel)
    vim.notify("Copied: " .. rel, vim.log.levels.INFO)
  end, opts)
  vim.keymap.set("n", "?", function()
    require("plugins.help").toggle()
  end, opts)

  -- Direct type-to-jump: typing any filename character immediately jumps to matching entries
  local chars = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_."
  for i = 1, #chars do
    local ch = chars:sub(i, i)
    vim.keymap.set("n", ch, function() append_query(ch) end, opts)
  end
end

function M.open(root)
  state.root = normalize(root or state.root or vim.fn.getcwd())

  if is_open() then
    vim.api.nvim_set_current_win(state.win)
    refresh_git()
    return
  end

  if not state.buf or not vim.api.nvim_buf_is_valid(state.buf) then
    state.buf = vim.api.nvim_create_buf(false, true)
    vim.bo[state.buf].buftype = "nofile"
    vim.bo[state.buf].bufhidden = "hide"
    vim.bo[state.buf].swapfile = false
    vim.bo[state.buf].filetype = "dotfiles_tree"
    vim.bo[state.buf].modifiable = false
    bind_tree_keys(state.buf)
  end

  vim.cmd("topleft " .. state.width .. "vsplit")
  state.win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(state.win, state.buf)

  local wo = vim.wo[state.win]
  wo.number = false
  wo.relativenumber = false
  wo.signcolumn = "no"
  wo.colorcolumn = ""
  wo.wrap = false
  wo.cursorline = true
  wo.winfixwidth = true
  wo.list = false
  wo.statusline = " Files"

  render()
  refresh_git()
end

function M.close()
  if state.win and vim.api.nvim_win_is_valid(state.win) then
    vim.api.nvim_win_close(state.win, true)
  end
  state.win = nil
end

function M.toggle()
  if is_open() then
    M.close()
  else
    M.open()
  end
end

function M.reveal(path)
  local target = path or vim.api.nvim_buf_get_name(0)
  if target == "" then
    M.open()
    return
  end
  target = normalize(target)
  local root = state.root or normalize(vim.fn.getcwd())
  if target:sub(1, #root) ~= root then
    root = normalize(vim.fs.dirname(target))
  end
  state.root = root

  local dir = vim.fs.dirname(target)
  while dir and #dir > #root and dir:sub(1, #root) == root do
    state.expanded[dir] = true
    local parent = vim.fs.dirname(dir)
    if parent == dir then
      break
    end
    dir = parent
  end

  M.open(root)
  for idx, node in ipairs(state.nodes) do
    if node.path == target then
      vim.api.nvim_win_set_cursor(state.win, { idx, 0 })
      break
    end
  end
end

function M.setup()
  setup_highlights()

  vim.api.nvim_create_user_command("TreeToggle", M.toggle, { desc = "Toggle file tree" })
  vim.api.nvim_create_user_command("TreeReveal", function() M.reveal() end, { desc = "Reveal current file in tree" })

  vim.keymap.set({ "n", "i" }, "<D-b>", M.toggle, { desc = "Toggle file tree" })
  vim.keymap.set({ "n", "i" }, "<D-S-e>", function() M.reveal() end, { desc = "Reveal file in tree" })
  vim.keymap.set("n", "<leader>e", M.toggle, { desc = "Toggle file tree" })
  vim.keymap.set("n", "<leader>E", function() M.reveal() end, { desc = "Reveal file in tree" })

  local group = vim.api.nvim_create_augroup("DotfilesTree", { clear = true })

  -- Replace netrw when opening a directory (e.g., `nvim .`)
  vim.api.nvim_create_autocmd("VimEnter", {
    group = group,
    callback = function()
      local arg = vim.fn.argv(0)
      if type(arg) == "string" and arg ~= "" and vim.fn.isdirectory(arg) == 1 then
        local dir = normalize(arg)
        vim.cmd.cd(dir)
        local dir_buf = vim.api.nvim_get_current_buf()
        vim.cmd("enew")
        pcall(vim.api.nvim_buf_delete, dir_buf, { force = true })
        M.open(dir)
      end
    end,
  })

  -- Refresh tree & git status on save or focus
  vim.api.nvim_create_autocmd({ "BufWritePost", "FocusGained", "DirChanged" }, {
    group = group,
    callback = function(args)
      if args.event == "DirChanged" then
        state.root = normalize(vim.fn.getcwd())
      end
      schedule_refresh()
    end,
  })

  vim.api.nvim_create_autocmd("BufEnter", {
    group = group,
    callback = function()
      -- Quit automatically if the tree is the only window left
      if is_open() and #vim.api.nvim_tabpage_list_wins(0) == 1 and vim.api.nvim_get_current_win() == state.win then
        vim.cmd("quit")
        return
      end
      if is_open() and vim.api.nvim_get_current_win() ~= state.win then
        render()
      end
    end,
  })
end

return M

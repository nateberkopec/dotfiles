local M = {}

local win_id = nil
local buf_id = nil

local LINES = {
  " Neovim Shortcuts",
  " ──────────────────────────────────────────",
  " General",
  "   Cmd+B  /  Space e     Toggle file tree",
  "   Cmd+P  /  Space f     Fuzzy find files",
  "   Cmd+Shift+F / Space / Live grep project",
  "   Cmd+S  /  Space w     Save file",
  "   Cmd+Z  /  Cmd+Shift+Z Undo / redo",
  "   Cmd+Shift+E / Space E Reveal file in tree",
  "   Space y / Space Y     Copy path / path:line",
  "   ]b / [b  or  Click    Next / prev open file",
  "   Space ?               Toggle this help",
  "   Ctrl+h/j/k/l          Move between splits",
  "   Esc                   Clear search highlight",
  "",
  " File Tree (when focused)",
  "   Type any letters      Jump to file/folder",
  "   Tab / Shift+Tab       Next / prev match",
  "   Esc / Backspace       Clear / edit filter",
  "   Click / Enter         Open file / toggle dir",
  "   Right / Left          Expand / collapse dir",
  "   Shift+Left            Collapse entire tree",
  "   Ctrl+n                New file or dir/",
  "   Ctrl+r / Ctrl+d       Rename / delete",
  "   Ctrl+y                Copy relative path",
  "   ?                     Toggle this help",
  "",
  " Markdown & Git",
  "   Space x               Toggle - [ ] checkbox",
  "   Enter (on link)       Follow link / URL",
  "   ]c / [c               Next / prev git change",
  "",
  " LSP (when server installed)",
  "   gd / gr / K           Def / refs / hover",
  "   Space rn / Space ca   Rename / code action",
  "   [d / ]d / Space d     Diag prev/next/float",
  "",
  " Private Project Configs",
  "   :ProjectConfig        Edit project config",
  "   :ProjectPlugin <name> Edit project plugin",
  "   :ProjectReload        Reload project config",
  "",
  " Press Esc, q, or ? to close",
}

function M.close()
  if win_id and vim.api.nvim_win_is_valid(win_id) then
    vim.api.nvim_win_close(win_id, true)
  end
  win_id = nil
end

function M.toggle()
  if win_id and vim.api.nvim_win_is_valid(win_id) then
    M.close()
    return
  end

  if not buf_id or not vim.api.nvim_buf_is_valid(buf_id) then
    buf_id = vim.api.nvim_create_buf(false, true)
    vim.bo[buf_id].buftype = "nofile"
    vim.bo[buf_id].bufhidden = "hide"
    vim.bo[buf_id].swapfile = false
    vim.bo[buf_id].modifiable = true
    vim.api.nvim_buf_set_lines(buf_id, 0, -1, false, LINES)
    vim.bo[buf_id].modifiable = false

    local opts = { buffer = buf_id, silent = true, nowait = true }
    vim.keymap.set("n", "<Esc>", M.close, opts)
    vim.keymap.set("n", "q", M.close, opts)
    vim.keymap.set("n", "?", M.close, opts)
  end

  local width = 46
  local height = math.min(#LINES, vim.o.lines - 4)
  local row = math.max(1, math.floor((vim.o.lines - height) / 2) - 1)
  local col = math.max(0, math.floor((vim.o.columns - width) / 2))

  win_id = vim.api.nvim_open_win(buf_id, true, {
    relative = "editor",
    width = width,
    height = height,
    row = row,
    col = col,
    style = "minimal",
    border = "rounded",
    title = " Cheatsheet ",
    title_pos = "center",
  })
end

function M.setup()
  vim.api.nvim_create_user_command("Cheatsheet", M.toggle, { desc = "Show keyboard shortcuts" })
  vim.keymap.set("n", "<leader>?", M.toggle, { desc = "Show keyboard shortcuts" })
end

return M

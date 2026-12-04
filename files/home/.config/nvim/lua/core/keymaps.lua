local map = vim.keymap.set

-- Clear search highlight
map("n", "<Esc>", "<cmd>nohlsearch<CR>", { desc = "Clear search highlight" })

-- Window navigation
map("n", "<C-h>", "<C-w>h", { desc = "Move to left window" })
map("n", "<C-j>", "<C-w>j", { desc = "Move to lower window" })
map("n", "<C-k>", "<C-w>k", { desc = "Move to upper window" })
map("n", "<C-l>", "<C-w>l", { desc = "Move to right window" })

-- Move smoothly across soft-wrapped lines
map({ "n", "x" }, "j", "v:count == 0 ? 'gj' : 'j'", { expr = true, silent = true })
map({ "n", "x" }, "k", "v:count == 0 ? 'gk' : 'k'", { expr = true, silent = true })

-- Save, undo/redo & quit convenience (Cmd keys work in Ghostty via Kitty keyboard protocol)
map("n", "<D-s>", "<cmd>write<CR>", { desc = "Save file" })
map("i", "<D-s>", "<Esc><cmd>write<CR>a", { desc = "Save file" })
map("n", "<D-z>", "u", { desc = "Undo" })
map("i", "<D-z>", "<C-o>u", { desc = "Undo" })
map("n", "<D-S-z>", "<C-r>", { desc = "Redo" })
map("i", "<D-S-z>", "<C-o><C-r>", { desc = "Redo" })
map("n", "<leader>w", "<cmd>write<CR>", { desc = "Save file" })
map("n", "<leader>q", "<cmd>quit<CR>", { desc = "Quit window" })

-- Copy relative file path (or path:line) to clipboard
map("n", "<leader>y", function()
  local rel = vim.fn.expand("%:.")
  if rel == "" then
    return
  end
  vim.fn.setreg("+", rel)
  vim.notify("Copied: " .. rel, vim.log.levels.INFO)
end, { desc = "Copy relative file path" })

map("n", "<leader>Y", function()
  local rel = vim.fn.expand("%:.")
  if rel == "" then
    return
  end
  local target = rel .. ":" .. vim.api.nvim_win_get_cursor(0)[1]
  vim.fn.setreg("+", target)
  vim.notify("Copied: " .. target, vim.log.levels.INFO)
end, { desc = "Copy relative file path with line" })

-- Quickfix navigation (for :grep)
map("n", "]q", "<cmd>cnext<CR>", { desc = "Next quickfix item" })
map("n", "[q", "<cmd>cprev<CR>", { desc = "Previous quickfix item" })

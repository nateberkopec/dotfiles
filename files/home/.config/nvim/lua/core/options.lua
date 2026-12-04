vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- Disable built-in netrw in favor of plugins.tree
vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1

local opt = vim.opt

-- Display
opt.number = true
opt.signcolumn = "yes"
opt.colorcolumn = "80"
opt.cursorline = true
opt.scrolloff = 4
opt.sidescrolloff = 4
opt.laststatus = 3
opt.showmode = false
opt.termguicolors = true
opt.fillchars = { eob = " ", vert = "│" }

-- Trailing whitespace & EOF newline (mirrors former VS Code defaults)
opt.list = true
opt.listchars = { trail = "·", tab = "» ", nbsp = "␣" }
opt.fixendofline = true

-- Indentation
opt.expandtab = true
opt.shiftwidth = 2
opt.tabstop = 2
opt.softtabstop = 2
opt.smartindent = true

-- Search & grep
opt.ignorecase = true
opt.smartcase = true
opt.grepprg = "rg --vimgrep --smart-case"
opt.grepformat = "%f:%l:%c:%m"

-- Splits, mouse, clipboard
opt.splitright = true
opt.splitbelow = true
opt.mouse = "a"
opt.mousescroll = "ver:3,hor:6"
opt.clipboard = "unnamedplus"

-- Files, autoreload, undo
opt.autoread = true
opt.updatetime = 250
opt.undofile = true
opt.swapfile = false
opt.confirm = true

-- Inherit Ghostty's background so the terminal theme shines through
vim.api.nvim_set_hl(0, "Normal", { bg = "NONE" })
vim.api.nvim_set_hl(0, "NormalNC", { bg = "NONE" })
vim.api.nvim_set_hl(0, "SignColumn", { bg = "NONE" })
vim.api.nvim_set_hl(0, "EndOfBuffer", { bg = "NONE" })

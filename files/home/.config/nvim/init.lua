-- Core Neovim configuration (zero third-party plugins)
require("core.options")
require("core.autocmds")
require("core.keymaps")

-- First-party plugins
require("plugins.tree").setup()
require("plugins.gitsigns").setup()
require("plugins.markdown").setup()
require("plugins.statusline").setup()
require("plugins.tabline").setup()
require("plugins.projects").setup()
require("plugins.help").setup()

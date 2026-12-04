local M = {}

local loaded = {}

function M.projects_dir()
  return vim.fn.stdpath("config") .. "/projects"
end

function M.detect_project(start_path)
  local base = start_path or vim.api.nvim_buf_get_name(0)
  if base == "" then
    base = vim.fn.getcwd()
  end
  local git_root = vim.fs.root(base, ".git")
  local root = git_root or vim.fn.getcwd()
  local real = vim.uv.fs_realpath(root) or vim.fs.normalize(root)
  real = (real:gsub("/$", ""))
  local name = vim.fn.fnamemodify(real, ":t")
  return name, real
end

local function load_lua_file(filepath, ctx)
  local chunk, err = loadfile(filepath)
  if not chunk then
    vim.notify("Project config error (" .. filepath .. "): " .. tostring(err), vim.log.levels.ERROR)
    return false
  end
  local ok, result = pcall(chunk, ctx)
  if not ok then
    vim.notify("Project config failed (" .. filepath .. "): " .. tostring(result), vim.log.levels.ERROR)
    return false
  end
  if type(result) == "function" then
    local fn_ok, fn_err = pcall(result, ctx)
    if not fn_ok then
      vim.notify("Project config failed (" .. filepath .. "): " .. tostring(fn_err), vim.log.levels.ERROR)
      return false
    end
  elseif type(result) == "table" and type(result.setup) == "function" then
    local setup_ok, setup_err = pcall(result.setup, ctx)
    if not setup_ok then
      vim.notify("Project plugin setup failed (" .. filepath .. "): " .. tostring(setup_err), vim.log.levels.ERROR)
      return false
    end
  end
  return true
end

function M.load(force)
  local name, root = M.detect_project()
  if not name or name == "" then
    return
  end
  if loaded[name] and not force then
    return
  end

  local dir = M.projects_dir()
  local ctx = { name = name, root = root }
  local loaded_any = false

  -- 1. Single-file private project config: ~/.config/nvim/projects/<name>.lua
  local single_file = dir .. "/" .. name .. ".lua"
  if vim.fn.filereadable(single_file) == 1 then
    loaded_any = load_lua_file(single_file, ctx) or loaded_any
  end

  -- 2. Directory-based private project config & plugins: ~/.config/nvim/projects/<name>/
  local project_dir = dir .. "/" .. name
  if vim.fn.isdirectory(project_dir) == 1 then
    local rtp = vim.opt.runtimepath:get()
    if not vim.tbl_contains(rtp, project_dir) then
      vim.opt.runtimepath:prepend(project_dir)
    end

    local init_file = project_dir .. "/init.lua"
    if vim.fn.filereadable(init_file) == 1 then
      loaded_any = load_lua_file(init_file, ctx) or loaded_any
    end

    local plugins_dir = project_dir .. "/plugins"
    if vim.fn.isdirectory(plugins_dir) == 1 then
      local files = {}
      for entry, ftype in vim.fs.dir(plugins_dir) do
        if (ftype == "file" or ftype == "link") and entry:sub(-4) == ".lua" then
          files[#files + 1] = plugins_dir .. "/" .. entry
        end
      end
      table.sort(files)
      for _, plugin_file in ipairs(files) do
        loaded_any = load_lua_file(plugin_file, ctx) or loaded_any
      end
    end
  end

  loaded[name] = loaded_any or true
end

function M.edit_config()
  local name = M.detect_project()
  local dir = M.projects_dir()
  vim.fn.mkdir(dir, "p")
  local target = dir .. "/" .. name .. ".lua"
  if vim.fn.filereadable(target) == 0 then
    vim.fn.writefile({
      "-- Private Neovim config for project: " .. name,
      "-- Loaded automatically from ~/.config/nvim/projects/" .. name .. ".lua",
      "-- For multiple project plugins, put them in ~/.config/nvim/projects/" .. name .. "/plugins/*.lua",
      "return function(project)",
      "  -- project.name, project.root",
      "end",
    }, target)
  end
  vim.cmd("vsplit " .. vim.fn.fnameescape(target))
end

function M.edit_plugin(plugin_name)
  if not plugin_name or vim.trim(plugin_name) == "" then
    vim.notify("Usage: :ProjectPlugin <name>", vim.log.levels.WARN)
    return
  end
  local name = M.detect_project()
  local plugins_dir = M.projects_dir() .. "/" .. name .. "/plugins"
  vim.fn.mkdir(plugins_dir, "p")
  local clean = plugin_name:gsub("%.lua$", "")
  local target = plugins_dir .. "/" .. clean .. ".lua"
  if vim.fn.filereadable(target) == 0 then
    vim.fn.writefile({
      "-- Private Neovim plugin '" .. clean .. "' for project: " .. name,
      "local M = {}",
      "",
      "function M.setup(project)",
      "  -- project.name, project.root",
      "end",
      "",
      "return M",
    }, target)
  end
  vim.cmd("vsplit " .. vim.fn.fnameescape(target))
end

function M.setup()
  vim.api.nvim_create_user_command("ProjectConfig", M.edit_config, {
    desc = "Open private per-project Neovim config",
  })
  vim.api.nvim_create_user_command("ProjectPlugin", function(opts)
    M.edit_plugin(opts.args)
  end, {
    nargs = 1,
    desc = "Create or open a private per-project plugin",
  })
  vim.api.nvim_create_user_command("ProjectReload", function()
    M.load(true)
    vim.notify("Reloaded private project config", vim.log.levels.INFO)
  end, {
    desc = "Reload private per-project Neovim config",
  })

  local group = vim.api.nvim_create_augroup("DotfilesProjects", { clear = true })
  vim.api.nvim_create_autocmd({ "VimEnter", "DirChanged" }, {
    group = group,
    callback = function()
      M.load(false)
    end,
  })
end

return M

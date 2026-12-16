require "open3"
require "securerandom"
require "test_helper"

class NvimPluginsTest < Minitest::Test
  def setup
    @system = Dotfiles::SystemAdapter.new
    @nvim = find_nvim
    skip "neovim not installed" unless @nvim
    @config_dir = File.expand_path("../../files/home/.config/nvim", __dir__)
  end

  def test_init_and_all_plugins_load_cleanly
    lua = <<~LUA
      vim.opt.rtp:prepend(#{@config_dir.inspect})
      dofile(#{File.join(@config_dir, "init.lua").inspect})

      local tree = require("plugins.tree")
      local statuses, ignored, dirty = tree._parse_git_status(" M a.md\\0?? sub/b.md\\0!! tmp/c.log\\0", "/repo")
      assert(statuses["/repo/a.md"] == " M", "expected modified status")
      assert(statuses["/repo/sub/b.md"] == "??", "expected untracked status")
      assert(ignored["/repo/tmp/c.log"] == true, "expected ignored flag")
      assert(dirty["/repo/sub"] == true, "expected parent dir marked dirty")
      assert(dirty["/repo"] == true, "expected root dir marked dirty")

      local matches = tree._find_matches({
        { name = "repo/", is_root = true },
        { name = "config" },
        { name = "my_config.yml" },
        { name = "README.md" },
      }, "con")
      assert(#matches == 2 and matches[1] == 2 and matches[2] == 3, "expected prefix match before substring match")

      local gitsigns = require("plugins.gitsigns")
      local signs = gitsigns._compute_signs("one\\ntwo\\n", "one\\nTWO\\nthree\\n")
      assert(#signs == 2, "expected 2 changed/added lines, got " .. #signs)
      assert(signs[1].line == 2 and signs[1].kind == "change", "expected line 2 change")
      assert(signs[2].line == 3 and signs[2].kind == "change", "expected line 3 change")

      local add_signs = gitsigns._compute_signs("one\\n", "one\\ntwo\\n")
      assert(#add_signs == 1 and add_signs[1].line == 2 and add_signs[1].kind == "add", "expected line 2 add")

      local del_signs = gitsigns._compute_signs("one\\ntwo\\n", "one\\n")
      assert(#del_signs == 1 and del_signs[1].kind == "delete", "expected delete sign")

      local md = require("plugins.markdown")
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "- [ ] todo" })
      vim.api.nvim_win_set_cursor(0, { 1, 0 })
      md.toggle_checkbox()
      assert(vim.api.nvim_get_current_line() == "- [x] todo", "expected checked box")
      md.toggle_checkbox()
      assert(vim.api.nvim_get_current_line() == "- [ ] todo", "expected unchecked box")

      local projects = require("plugins.projects")
      assert(type(projects.detect_project) == "function", "expected detect_project")
      local picker = require("plugins.picker")
      local p_path, p_line, p_col = picker._parse_grep_line("lib/foo.rb:42:7:def bar")
      assert(p_path == "lib/foo.rb" and p_line == 42 and p_col == 7, "expected parsed grep match")
      assert(picker._parse_grep_line("invalid") == nil, "expected nil on invalid grep line")
      local lsp = require("plugins.lsp")
      assert(type(lsp.servers.ruby_lsp) == "table", "expected ruby_lsp server config")
      assert(vim.fn.exists(":TreeToggle") == 2, "expected :TreeToggle")
      assert(vim.fn.exists(":FindFiles") == 2, "expected :FindFiles")
      assert(vim.fn.exists(":LiveGrep") == 2, "expected :LiveGrep")
      assert(vim.fn.exists(":ProjectConfig") == 2, "expected :ProjectConfig")
      assert(vim.fn.exists(":ProjectPlugin") == 2, "expected :ProjectPlugin")
      assert(vim.fn.exists(":Cheatsheet") == 2, "expected :Cheatsheet")
      assert(type(_G.DotfilesTabline) == "function", "expected tabline renderer")
      print("NVIM_OK")
    LUA

    output, status = run_nvim_lua(lua)
    assert status.success?, "nvim failed:\n#{output}"
    assert_includes output, "NVIM_OK"
  end

  def test_private_project_config_and_plugin_loading
    with_temp_dir do |tmpdir|
      xdg_config = File.join(tmpdir, "xdg")
      project_dir = File.join(tmpdir, "myproj")
      @system.mkdir_p(File.join(project_dir, ".git"))
      @system.mkdir_p(File.join(xdg_config, "nvim", "projects", "myproj", "plugins"))
      @system.write_file(File.join(xdg_config, "nvim", "projects", "myproj.lua"), <<~LUA)
        return function(ctx)
          vim.g.test_project_name = ctx.name
        end
      LUA
      @system.write_file(File.join(xdg_config, "nvim", "projects", "myproj", "plugins", "hello.lua"), <<~LUA)
        local M = {}
        function M.setup(ctx)
          vim.g.test_plugin_root = ctx.root
        end
        return M
      LUA

      lua = <<~LUA
        vim.opt.rtp:prepend(#{@config_dir.inspect})
        dofile(#{File.join(@config_dir, "init.lua").inspect})
        vim.cmd.cd(#{project_dir.inspect})
        require("plugins.projects").load(true)
        assert(vim.g.test_project_name == "myproj", "expected project config loaded")
        assert(vim.g.test_plugin_root ~= nil, "expected project plugin loaded")
        print("PROJECT_OK")
      LUA

      output, status = run_nvim_lua(lua, {"XDG_CONFIG_HOME" => xdg_config})
      assert status.success?, "nvim failed:\n#{output}"
      assert_includes output, "PROJECT_OK"
    end
  end

  private

  def find_nvim
    candidates = [
      ["which", "nvim"],
      ["mise", "which", "nvim"]
    ]
    candidates.each do |cmd|
      path, status = Open3.capture2e(*cmd)
      candidate = path.lines.first.to_s.strip
      next unless status.success? && !candidate.empty? && @system.file_exist?(candidate)

      _, ver_status = Open3.capture2e(candidate, "--version")
      return candidate if ver_status.success?
    end
    nil
  end

  def run_nvim_lua(lua, env = {})
    with_temp_dir do |dir|
      script = File.join(dir, "test.lua")
      @system.write_file(script, lua)
      Open3.capture2e(env, @nvim, "--headless", "-u", "NONE", "-c", "luafile #{script}", "-c", "qa!")
    end
  end

  def with_temp_dir
    dir = File.join("/tmp", "nvim-plugins-test-#{SecureRandom.hex(8)}")
    @system.mkdir_p(dir)
    yield dir
  ensure
    @system.rm_rf(dir) if dir
  end
end

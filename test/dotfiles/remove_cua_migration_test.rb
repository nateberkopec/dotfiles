require "test_helper"

class RemoveCuaMigrationTest < Minitest::Test
  include SystemAssertions

  MISE_EXISTS = ["bash", "-c", 'command -v -- "$1" >/dev/null 2>&1', "dotfiles", "mise"].freeze
  BOOTOUT = ["bash", "-c", 'launchctl bootout "gui/$(id -u)/$1" 2>/dev/null || true', "dotfiles", "dev.mise.cua-driver"].freeze
  STOP = ["bash", "-c", "pkill -x cua-driver 2>/dev/null || true", "dotfiles"].freeze

  def test_removes_cua_artifacts_and_uninstalls_tool_for_admin_macos
    stub_macos_environment(groups: "admin staff", tool_installed: true)
    seed_cua_files

    migration.up

    assert_executed!(BOOTOUT)
    assert_executed!(STOP)
    assert_executed!(uninstall_command)
    (macos_user_paths + ["/Applications/CuaDriver.app", launcher_path]).each do |path|
      refute @fake_system.file_exist?(path), "Expected #{path} to be removed"
    end
  end

  def test_preserves_system_applications_bundle_for_non_admin_macos
    stub_macos_environment(groups: "staff", tool_installed: false)
    seed_cua_files

    migration.up

    assert_executed!(BOOTOUT)
    assert_executed!(STOP)
    refute @fake_system.received_operation?(:execute!, uninstall_command, {quiet: true})
    (macos_user_paths + [launcher_path]).each do |path|
      refute @fake_system.file_exist?(path), "Expected #{path} to be removed"
    end
    assert @fake_system.file_exist?("/Applications/CuaDriver.app")
  end

  def test_removes_only_launcher_script_off_macos
    @fake_system.stub_command(MISE_EXISTS, "", exit_status: 0)
    @fake_system.stub_command(where_command, "", exit_status: 1)
    @fake_system.stub_file_content(launcher_path, "#!/bin/bash")

    migration.up

    refute @fake_system.file_exist?(launcher_path)
    [BOOTOUT, STOP, uninstall_command].each do |cmd|
      refute @fake_system.received_operation?(:execute!, cmd, {quiet: true})
    end
  end

  def test_down_is_not_implemented
    assert_raises(NotImplementedError) { migration.down }
  end

  private

  def migration
    Dotfiles::Migration::RemoveCua.new(dotfiles_dir: @dotfiles_dir, home: @home, system: @fake_system)
  end

  def stub_macos_environment(groups:, tool_installed:)
    @fake_system.stub_macos
    @fake_system.stub_command(["groups"], groups, exit_status: 0)
    @fake_system.stub_command(MISE_EXISTS, "", exit_status: 0)
    @fake_system.stub_command(where_command, tool_installed ? "/tmp/cua" : "", exit_status: tool_installed ? 0 : 1)
  end

  def seed_cua_files
    (macos_user_paths + ["/Applications/CuaDriver.app", launcher_path]).each { |path| @fake_system.stub_file_content(path, "cua") }
  end

  def macos_user_paths
    [
      File.join(@home, "Library", "LaunchAgents", "dev.mise.cua-driver.plist"),
      File.join(@home, "Applications", "CuaDriver.app"),
      File.join(@home, "Library", "Logs", "cua-driver.out.log"),
      File.join(@home, "Library", "Logs", "cua-driver.err.log")
    ]
  end

  def launcher_path
    File.join(@home, ".local", "share", "dotfiles", "cua-driver")
  end

  def where_command
    ["mise", "--cd", @home, "where", "github:trycua/cua"]
  end

  def uninstall_command
    ["mise", "--cd", @home, "uninstall", "--yes", "--all", "github:trycua/cua"]
  end
end

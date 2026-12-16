class Dotfiles::Migration::RemoveCua < Dotfiles::Migration
  VERSION = 202612160001
  TOOL = "github:trycua/cua".freeze
  LABEL = "dev.mise.cua-driver".freeze

  def up
    remove_macos_artifacts if @system.macos?
    @system.rm_rf(File.join(@home, ".local", "share", "dotfiles", "cua-driver"))
    execute(command("mise", "--cd", @home, "uninstall", "--yes", "--all", TOOL)) if tool_installed?
  end

  def down
    raise NotImplementedError, "This migration removes the retired Cua Driver app, launch agent, and tool and cannot be safely reversed."
  end

  private

  def remove_macos_artifacts
    execute(shell_script('launchctl bootout "gui/$(id -u)/$1" 2>/dev/null || true', LABEL))
    execute(shell_script("pkill -x cua-driver 2>/dev/null || true"))
    macos_paths.each { |path| @system.rm_rf(path) }
  end

  def macos_paths
    paths = [
      File.join(@home, "Library", "LaunchAgents", "#{LABEL}.plist"),
      File.join(@home, "Applications", "CuaDriver.app"),
      File.join(@home, "Library", "Logs", "cua-driver.out.log"),
      File.join(@home, "Library", "Logs", "cua-driver.err.log")
    ]
    paths << "/Applications/CuaDriver.app" if admin_user?
    paths
  end

  def admin_user?
    groups, status = @system.execute(command("groups"))
    status == 0 && groups.split.include?("admin")
  end

  def tool_installed?
    command_exists?("mise") && command_succeeds?(command("mise", "--cd", @home, "where", TOOL))
  end
end

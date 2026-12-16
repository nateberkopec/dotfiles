class Dotfiles::Migration::MigrateOmniWMToLuau < Dotfiles::Migration
  VERSION = 202612160001
  LEGACY_SETTINGS_FILES = [
    ".config/omniwm/settings.toml",
    ".config/omniwm/settings.toml.pre-v2",
    ".config/omniwm/settings.toml.pre-v5",
    ".config/omniwm/shell/shell.toml"
  ].freeze
  STOP_OMNIWM_SCRIPT = "pkill -x OmniWM 2>/dev/null || true; for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -x OmniWM >/dev/null || break; sleep 0.5; done"

  macos_only

  def up
    @system.rm_rf(LEGACY_SETTINGS_FILES.map { |path| File.join(@home, path) })
    restart_omniwm if !ENV["CI"] && admin_user?
  end

  def down
    raise NotImplementedError, "This migration removes legacy OmniWM TOML settings after migrating to settings.luau."
  end

  private

  def admin_user?
    groups, status = @system.execute(command("groups"))
    status == 0 && groups.split.include?("admin")
  end

  def restart_omniwm
    execute(shell_script(STOP_OMNIWM_SCRIPT))
    execute(shell_script('launchctl kickstart -k "gui/$(id -u)/dev.mise.omniwm"'))
  end
end

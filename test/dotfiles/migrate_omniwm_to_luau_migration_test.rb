require "test_helper"

class MigrateOmniWMToLuauMigrationTest < Minitest::Test
  include SystemAssertions

  def test_removes_legacy_toml_files_and_restarts_omniwm_for_admin_user
    @fake_system.stub_macos
    @fake_system.stub_command(["groups"], "admin staff")

    migration.up

    assert_equal expected_removed_paths, @fake_system.operations.select { |op| op.first == :rm_rf }.map(&:last)
    assert_executed!(stop_omniwm_command)
    assert_executed!(kickstart_omniwm_command)
  end

  def test_removes_legacy_toml_files_without_restarting_for_non_admin_user
    @fake_system.stub_macos
    @fake_system.stub_command(["groups"], "staff")

    migration.up

    assert_equal expected_removed_paths, @fake_system.operations.select { |op| op.first == :rm_rf }.map(&:last)
    refute @fake_system.operations.any? { |op| op.first == :execute! }
  end

  def test_ci_removes_legacy_toml_files_without_restarting_omniwm
    @fake_system.stub_macos
    @fake_system.stub_command(["groups"], "admin staff")

    with_ci { migration.up }

    assert_equal expected_removed_paths, @fake_system.operations.select { |op| op.first == :rm_rf }.map(&:last)
    refute @fake_system.operations.any? { |op| op.first == :execute! }
  end

  private

  def migration
    Dotfiles::Migration::MigrateOmniWMToLuau.new(
      dotfiles_dir: @dotfiles_dir,
      home: @home,
      system: @fake_system
    )
  end

  def expected_removed_paths
    Dotfiles::Migration::MigrateOmniWMToLuau::LEGACY_SETTINGS_FILES.map { |path| File.join(@home, path) }
  end

  def stop_omniwm_command
    ["bash", "-c", Dotfiles::Migration::MigrateOmniWMToLuau::STOP_OMNIWM_SCRIPT, "dotfiles"]
  end

  def kickstart_omniwm_command
    ["bash", "-c", 'launchctl kickstart -k "gui/$(id -u)/dev.mise.omniwm"', "dotfiles"]
  end
end

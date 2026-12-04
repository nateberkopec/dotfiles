require "digest"
require "test_helper"

class InstallNvimLauncherAppStepTest < StepTestCase
  step_class Dotfiles::Step::InstallNvimLauncherAppStep

  def setup
    super
    @fake_system.stub_macos
    @script_content = "on run\nend run\n"
    @script_path = File.join(@dotfiles_dir, "files", "nvim-launcher", "neovim-launcher.applescript")
    @app_path = File.join(@home, "Applications", "Neovim.app")
    @plist_path = File.join(@app_path, "Contents", "Info.plist")
    @sha256 = Digest::SHA256.hexdigest(@script_content)
    @fake_system.stub_file_content(@script_path, @script_content)
  end

  def test_should_not_run_in_ci
    with_ci do
      refute_should_run
      assert_complete
    end
  end

  def test_should_not_run_on_non_macos
    @fake_system.stub_macos(false)
    @fake_system.stub_debian
    refute_should_run
    assert_complete
  end

  def test_should_run_when_app_is_missing
    assert_should_run
    assert_incomplete
  end

  def test_complete_when_plist_sha_matches
    @fake_system.stub_file_content(@plist_path, "<plist/>")
    @fake_system.stub_command(
      ["/usr/libexec/PlistBuddy", "-c", "Print :DotfilesSourceSHA256", @plist_path],
      "#{@sha256}\n",
      exit_status: 0
    )

    refute_should_run
    assert_complete
  end

  def test_incomplete_when_plist_sha_differs
    @fake_system.stub_file_content(@plist_path, "<plist/>")
    @fake_system.stub_command(
      ["/usr/libexec/PlistBuddy", "-c", "Print :DotfilesSourceSHA256", @plist_path],
      "old-sha\n",
      exit_status: 0
    )

    assert_should_run
    assert_incomplete
  end

  def test_run_compiles_configures_signs_and_registers_app
    step.run

    assert_executed(["/usr/bin/osacompile", "-o", @app_path, @script_path])
    assert_executed(["/usr/libexec/PlistBuddy", "-c", "Add :CFBundleIdentifier string #{Dotfiles::Step::InstallNvimLauncherAppStep::BUNDLE_ID}", @plist_path])
    assert_executed(["/usr/libexec/PlistBuddy", "-c", "Add :DotfilesSourceSHA256 string #{@sha256}", @plist_path])
    assert_executed(["/usr/bin/codesign", "--force", "--deep", "--sign", "-", @app_path])
    assert_executed([Dotfiles::Step::InstallNvimLauncherAppStep::LSREGISTER, "-f", @app_path])
  end
end

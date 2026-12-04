require "test_helper"

class ConfigureFileAssociationsStepTest < StepTestCase
  step_class Dotfiles::Step::ConfigureFileAssociationsStep

  def setup
    super
    @fake_system.stub_macos
    write_config(:file_associations, {
      "file_associations" => {
        "com.nateberkopec.neovim-launcher" => [".md"]
      }
    })
  end

  def test_should_not_run_when_handler_matches
    @fake_system.stub_command(
      "duti -x .md 2>/dev/null",
      "Neovim\n/Users/test/Applications/Neovim.app\ncom.nateberkopec.neovim-launcher",
      0
    )
    refute_should_run
  end

  def test_should_not_run_in_ci
    with_ci { refute_should_run }
  end

  def test_complete_in_ci_without_checking_handlers
    with_ci do
      assert_complete
      refute_executed("duti -x .md 2>/dev/null")
    end
  end

  def test_skips_with_reason_when_duti_is_unavailable
    @fake_system.stub_command("command -v duti >/dev/null 2>&1", "", exit_status: 1)

    refute_should_run
    assert_complete
    assert_equal 1, step.notices.size
    assert_includes step.notices.first[:message], "duti is not available"
    refute_executed("duti -x .md 2>/dev/null")
    refute_executed("duti -s com.nateberkopec.neovim-launcher .md all")
  end

  def test_runs_duti_command_for_each_extension
    step.run
    assert_executed("duti -s com.nateberkopec.neovim-launcher .md all")
  end

  def test_complete_when_handler_matches
    @fake_system.stub_command(
      "duti -x .md 2>/dev/null",
      "Neovim\n/Users/test/Applications/Neovim.app\ncom.nateberkopec.neovim-launcher",
      0
    )
    assert_complete
  end

  def test_incomplete_when_handler_differs
    @fake_system.stub_command(
      "duti -x .md 2>/dev/null",
      "TextEdit\n/System/Applications/TextEdit.app\ncom.apple.TextEdit",
      0
    )
    assert_incomplete
  end

  def test_incomplete_when_duti_fails
    @fake_system.stub_command("duti -x .md 2>/dev/null", "", exit_status: 1)
    assert_incomplete
  end

  def test_does_not_query_applications_with_osascript
    step.run

    refute @fake_system.operations.any? { |operation| operation[1].to_s.include?("path to application id") }
  end

  def test_handles_multiple_extensions
    write_config(:file_associations, {
      "file_associations" => {
        "com.nateberkopec.neovim-launcher" => [".md", ".txt"],
        "com.apple.Safari" => [".html"]
      }
    })
    rebuild_step!

    step.run

    assert_executed("duti -s com.nateberkopec.neovim-launcher .md all")
    assert_executed("duti -s com.nateberkopec.neovim-launcher .txt all")
    assert_executed("duti -s com.apple.Safari .html all")
  end

  def test_complete_with_no_file_associations_configured
    write_config(:file_associations, {"file_associations" => {}})
    rebuild_step!
    assert_complete
  end
end

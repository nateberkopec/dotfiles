require "test_helper"

class OmniWMSettingsTest < Minitest::Test
  include OmniWMSettingsHelper

  def test_assigns_only_the_intentional_hotkeys
    assert_equal expected_hotkeys, hotkeys.reject { |_, binding| binding == "Unassigned" }
  end

  def test_disables_unused_default_hotkeys
    disabled_hotkey_ids.each { |id| assert_equal "Unassigned", hotkeys.fetch(id, "Unassigned") }
    # OmniWM 0.9.5 assigns defaults to undo/redo when omitted from hotkeys.
    assert_equal "Unassigned", hotkeys.fetch("undo")
    assert_equal "Unassigned", hotkeys.fetch("redo")
  end

  def test_uses_monitor_specific_automatic_column_widths
    assert_equal "auto", settings.dig("niri", "defaultContainerPrimarySpan")
    assert_equal true, settings.dig("niri", "fitToVisibleContainerCount")
    assert_equal 3, visible_container_counts.fetch("DELL G3223Q")
    assert_equal 2, visible_container_counts.fetch("Built-in Retina Display")
  end

  def test_hides_workspace_bar_in_native_fullscreen
    assert_equal true, settings.dig("workspaceBar", "hideInNativeFullscreen")
  end

  def test_keeps_native_macos_menu_bar_visible_with_non_full_width_shell_bar
    profile = shell_settings.dig("profiles", "default")
    assert_equal({"fullWidth" => false, "position" => "overlappingMenuBar"}, profile.fetch("workspaceBar"))
    built_in = profile.fetch("monitorBarOverrides").find { |m| m.fetch("monitorName") == "Built-in Retina Display" }
    assert_equal "fillLeftOfNotch", built_in.fetch("notchMode")
  end

  def test_preserves_custom_preferences_workspaces_and_app_rules
    assert_equal({"animationsEnabled" => false, "ipcEnabled" => true, "updateChecksEnabled" => false}, settings.fetch("general"))
    assert_equal({"shell" => "fish", "terminal" => "ghostty"}, settings.fetch("launcher"))
    assert_equal false, settings.dig("quakeTerminal", "enabled")
    assert_equal [1.0, 4.0], [settings.dig("borders", "width"), settings.dig("gaps", "size")]
    assert_equal %w[1 2 3 4 5 6 7], settings.fetch("workspaces").map { |ws| ws.fetch("name") }
    refute_includes settings.fetch("appRules").map { |rule| rule.fetch("bundleId") }, "company.thebrowser.dia"
  end

  private

  def hotkeys
    @hotkeys ||= settings.fetch("hotkeys").to_h { |hotkey| [hotkey.fetch("id"), hotkey.fetch("binding")] }
  end

  def expected_hotkeys
    direct_workspaces.merge(
      "switchWorkspace.previous" => "Option+Left Bracket",
      "switchWorkspace.next" => "Option+Right Bracket",
      "moveWindowToWorkspaceUp" => "Option+Shift+Left Bracket",
      "moveWindowToWorkspaceDown" => "Option+Shift+Right Bracket",
      "workspaceBackAndForth" => "Option+Tab",
      "focus.left" => "Option+H",
      "focus.down" => "Option+J",
      "focus.up" => "Option+K",
      "focus.right" => "Option+L",
      "move.left" => "Option+Shift+H",
      "move.down" => "Option+Shift+J",
      "move.up" => "Option+Shift+K",
      "move.right" => "Option+Shift+L",
      "moveColumn.left" => "Control+Option+H",
      "moveColumn.right" => "Control+Option+L",
      "balanceSizes" => "Option+Shift+B",
      "alignColumn.center" => "Option+C",
      "cycleSizeForward" => "Option+R",
      "cycleSizeBackward" => "Option+Shift+R",
      "toggleColumnTabbed" => "Option+W",
      "toggleOverview" => "Option+O",
      "toggleContainerFullPrimarySpan" => "Option+Shift+F",
      "toggleWorkspaceLayout" => "Hyper+T",
      "toggleFullscreen" => "Hyper+F",
      "focusMonitorNext" => "Hyper+M",
      "moveWindowToMonitor.left" => "Hyper+H",
      "moveWindowToMonitor.right" => "Hyper+L",
      "openCommandPalette" => "Hyper+Space"
    )
  end

  def direct_workspaces
    (0..8).to_h { |index| ["switchWorkspace.#{index}", "Option+#{index + 1}"] }
      .merge((0..8).to_h { |index| ["moveToWorkspace.#{index}", "Option+Shift+#{index + 1}"] })
  end

  def disabled_hotkey_ids
    %w[
      focusPrevious moveColumnToWorkspaceUp moveColumnToWorkspaceDown focusMonitorLast
      moveColumnToFirst moveColumnToLast focusColumnFirst focusColumnLast
      focusColumn.0 focusColumn.1 focusColumn.2 focusColumn.3 focusColumn.4 focusColumn.5
      focusColumn.6 focusColumn.7 focusColumn.8
      expandContainerToAvailablePrimarySpan resetWindowSecondarySpan
      resizeContainerPrimarySpan.shrink resizeContainerPrimarySpan.grow
      resizeWindowSecondarySpan.shrink resizeWindowSecondarySpan.grow
      raiseAllFloatingWindows openMenuAnywhere toggleQuakeTerminal undo redo
    ]
  end

  def visible_container_counts
    settings.fetch("monitorNiriOverrides").to_h { |m| [m.fetch("monitorName"), m.fetch("visibleContainerCount")] }
  end
end

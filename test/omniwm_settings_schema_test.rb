require "test_helper"

# OmniWM 0.9.5 rejects settings.luau outright and falls back to defaults when
# any key path is unknown, any hotkey action ID is unknown/unassignable/repeated,
# or a list entry omits a required field. The fixture lists the paths and
# assignable action IDs supported by the pinned version.
class OmniWMSettingsSchemaTest < Minitest::Test
  include OmniWMSettingsHelper

  def test_uses_strict_typed_luau_settings_format
    assert settings_source.start_with?("--!strict\n")
    assert_includes settings_source, "local settings: OmniWMSettings ="
    assert settings_source.strip.end_with?("return settings")
  end

  def test_declares_only_settings_omniwm_supports
    unknown = declared_paths(settings) - allowed_paths

    assert_empty unknown
  end

  def test_binds_only_valid_unique_assignable_actions
    ids = settings.fetch("hotkeys").map { |hotkey| hotkey.fetch("id") }

    assert_equal ids.uniq, ids
    assert_empty ids - allowed_hotkey_ids
  end

  def test_includes_required_fields_on_configured_list_entries
    assert_entries_have_keys("hotkeys", %w[id binding])
    assert_entries_have_keys("workspaces", %w[id name layoutType monitorAssignment])
    assert_entries_have_keys("appRules", %w[bundleId])
    assert_entries_have_keys("monitorNiriOverrides", %w[id monitorName])
    settings.fetch("workspaces").each do |workspace|
      assert workspace.dig("monitorAssignment", "type")
    end
  end

  private

  def assert_entries_have_keys(section, keys)
    settings.fetch(section).each do |entry|
      keys.each { |key| assert entry.key?(key), "Missing #{section}[].#{key}" }
    end
  end

  def declared_paths(node, prefix = nil)
    case node
    when Hash
      node.flat_map do |key, value|
        path = prefix ? "#{prefix}.#{key}" : key
        [path] + declared_paths(value, path)
      end
    when Array
      node.flat_map { |item| declared_paths(item, "#{prefix}[]") }.uniq
    else
      []
    end
  end

  def allowed_paths
    allowed_keys.reject { |key| key.start_with?("hotkeys.") }
  end

  def allowed_hotkey_ids
    allowed_keys.filter_map { |key| key.delete_prefix("hotkeys.") if key.start_with?("hotkeys.") }
  end

  def allowed_keys
    @allowed_keys ||= Dotfiles::SystemAdapter.new.read_file(
      File.join(@fixtures_dir, "omniwm", "allowed_settings_keys.txt")
    ).lines(chomp: true)
  end
end

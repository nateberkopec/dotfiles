require_relative "luau_table_parser"

module OmniWMSettingsHelper
  SETTINGS_PATH = File.expand_path("../../files/home/.config/omniwm/settings.luau", __dir__)

  def settings_source
    @settings_source ||= Dotfiles::SystemAdapter.new.read_file(SETTINGS_PATH)
  end

  def settings
    @settings ||= LuauTableParser.parse_settings(settings_source)
  end
end

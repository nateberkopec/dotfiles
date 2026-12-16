require_relative "luau_table_parser"

module OmniWMSettingsHelper
  SETTINGS_PATH = File.expand_path("../../files/home/.config/omniwm/settings.luau", __dir__)
  SHELL_PATH = File.expand_path("../../files/home/.config/omniwm/shell/shell.luau", __dir__)

  def settings_source
    @settings_source ||= Dotfiles::SystemAdapter.new.read_file(SETTINGS_PATH)
  end

  def settings
    @settings ||= LuauTableParser.parse_settings(settings_source)
  end

  def shell_settings
    @shell_settings ||= LuauTableParser.parse_return_table(Dotfiles::SystemAdapter.new.read_file(SHELL_PATH))
  end
end

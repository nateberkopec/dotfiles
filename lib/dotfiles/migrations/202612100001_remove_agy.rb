class Dotfiles::Migration::RemoveAgy < Dotfiles::Migration
  VERSION = 202612100001
  TOOL = "agy".freeze

  def up
    return unless command_exists?("mise")
    return unless command_succeeds?(mise_command("where", TOOL))

    execute(mise_command("uninstall", "--yes", "--all", TOOL))
  end

  def down
    raise NotImplementedError, "This migration uninstalls the retired Antigravity CLI and cannot be safely reversed."
  end

  private

  def mise_command(*args)
    command("mise", "--cd", @home, *args)
  end
end

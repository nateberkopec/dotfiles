require "digest"

class Dotfiles::Step::InstallNvimLauncherAppStep < Dotfiles::Step
  DESCRIPTION = "Builds Neovim.app launcher that opens files in Ghostty + Neovim.".freeze
  BUNDLE_ID = "com.nateberkopec.neovim-launcher".freeze
  PLIST_BUDDY = "/usr/libexec/PlistBuddy".freeze
  LSREGISTER = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister".freeze

  macos_only

  def self.display_name
    "Neovim Launcher App"
  end

  def self.depends_on
    [Dotfiles::Step::InstallVendorAppsStep]
  end

  def should_run?
    !ENV["CI"] && allowed_on_platform? && !complete?
  end

  def run
    return if ENV["CI"] || !allowed_on_platform?

    @system.mkdir_p(File.dirname(app_path))
    @system.rm_rf(app_path)
    compile_app
    configure_plist
    sign_and_register
  end

  def complete?
    super
    return true if ENV["CI"] || !allowed_on_platform?

    add_error("Neovim.app launcher is missing or outdated") unless app_current?
    @errors.empty?
  end

  private

  def compile_app
    output, status = execute(command("/usr/bin/osacompile", "-o", app_path, script_path))
    raise "Failed to compile Neovim.app: #{output}" unless status == 0
  end

  def configure_plist
    plist_commands.each do |expr|
      execute(command(PLIST_BUDDY, "-c", expr, plist_path))
    end
  end

  def sign_and_register
    execute(command("/usr/bin/codesign", "--force", "--deep", "--sign", "-", app_path))
    execute(command(LSREGISTER, "-f", app_path))
  end

  def plist_commands
    [
      "Delete :CFBundleIdentifier",
      "Add :CFBundleIdentifier string #{BUNDLE_ID}",
      "Delete :CFBundleName",
      "Add :CFBundleName string Neovim",
      "Delete :DotfilesSourceSHA256",
      "Add :DotfilesSourceSHA256 string #{source_sha256}",
      "Delete :CFBundleDocumentTypes",
      "Add :CFBundleDocumentTypes array",
      "Add :CFBundleDocumentTypes:0 dict",
      "Add :CFBundleDocumentTypes:0:CFBundleTypeName string Text Document",
      "Add :CFBundleDocumentTypes:0:CFBundleTypeRole string Editor",
      "Add :CFBundleDocumentTypes:0:LSHandlerRank string Alternate",
      "Add :CFBundleDocumentTypes:0:LSItemContentTypes array",
      "Add :CFBundleDocumentTypes:0:LSItemContentTypes:0 string net.daringfireball.markdown",
      "Add :CFBundleDocumentTypes:0:LSItemContentTypes:1 string public.plain-text",
      "Add :CFBundleDocumentTypes:0:LSItemContentTypes:2 string public.text"
    ]
  end

  def app_current?
    return false unless @system.file_exist?(plist_path)

    output, status = execute(command(PLIST_BUDDY, "-c", "Print :DotfilesSourceSHA256", plist_path))
    status == 0 && output.strip == source_sha256
  end

  def source_sha256
    Digest::SHA256.hexdigest(@system.read_file(script_path))
  end

  def script_path
    File.join(@dotfiles_dir, "files", "nvim-launcher", "neovim-launcher.applescript")
  end

  def app_path
    File.join(@home, "Applications", "Neovim.app")
  end

  def plist_path
    File.join(app_path, "Contents", "Info.plist")
  end
end

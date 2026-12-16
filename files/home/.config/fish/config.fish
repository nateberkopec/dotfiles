set -gx MISE_FISH_AUTO_ACTIVATE 0

fish_add_path ~/go/bin
fish_add_path ~/bin
fish_add_path ~/.local/bin

ulimit -S -n 4000

set -g fish_greeting

function fish_greeting
    set -l state_home "$HOME/.local/state"
    set -q XDG_STATE_HOME; and set state_home "$XDG_STATE_HOME"

    if test -e "$state_home/dotfiles/needs-run"
        set -l message 'Dotfiles changed on origin/main.'
        set -l update_command 'cd ~/.dotfiles && git switch main && git pull --ff-only && dotf run'
        if command -q gum
            printf '%s\n%s\n' "$message" "$update_command" | gum style --bold --foreground 214
        else
            printf '%s\n%s\n' "$message" "$update_command"
        end
    end

    set -l should_refresh 1
    set -l checked_at "$state_home/dotfiles/checked-at"
    if test -f "$checked_at"; and read -l last_check <"$checked_at"; and string match --quiet --regex '^\d+$' "$last_check"
        set -l now (date +%s)
        if test (math "$now - $last_check") -lt 300
            set should_refresh 0
        end
    end

    if test $should_refresh -eq 1
        set -l fish_bin (status fish-path)
        command "$fish_bin" --no-config --command 'source "$__fish_config_dir/functions/__dotf_refresh_update_notice.fish"; __dotf_refresh_update_notice' >/dev/null 2>&1 &
        disown $last_pid 2>/dev/null
    end
    return 0
end

set -x LANG en_US.UTF-8
set -x LC_ALL en_US.UTF-8
if status is-interactive
  set -x EDITOR "nvim"
  set -x VISUAL "nvim"
else
  set -x EDITOR true
  set -x VISUAL true
  set -x GIT_EDITOR true
end
set -x FZF_DEFAULT_COMMAND "fd --type f --hidden --follow --exclude .git"
set -x FZF_CTRL_T_COMMAND "$FZF_DEFAULT_COMMAND"
set -x FZF_CTRL_T_OPTS "--preview 'bat --color=always --style=numbers --line-range=:200 -- {}'"
set -x FZF_ALT_C_COMMAND "fd --type d --hidden --follow --exclude .git"
set -x FZF_ALT_C_OPTS "--preview 'eza --tree --color=always --level=2 -- {}'"
set -x AGENT_CMD "pi"
set -gx CLAUDE_CODE_DISABLE_AUTO_MEMORY 1
set -gx HOMEBREW_AUTO_UPDATE_SECS 604800
set -gx HOMEBREW_NO_REQUIRE_TAP_TRUST 1

# Suppress pi's startup update/package-update notices for normal agent sessions.
# Leave package-management subcommands online so `pi update` still works.
function pi
  # Keep Pi on the machine-wide Node instead of a project's pinned version.
  set -l node_root (mise -C "$HOME" where node); or return
  set -lx PATH "$node_root/bin" $PATH

  if test (count $argv) -gt 0
    switch $argv[1]
      case install remove uninstall update list
        command pi $argv
        return
    end
  end

  set -l mode allowlist
  if string match -qr '^[1-9][0-9]*$' -- "$PI_SUBAGENT_DEPTH"; and test -n "$PI_DATASAFE_MODE"
    set mode $PI_DATASAFE_MODE
  end
  NONINTERACTIVE=1 PI_DATASAFE_MODE=$mode PI_SKIP_VERSION_CHECK=1 command pi $argv
end

function pi-unsafe --description 'Start Pi without data-safety restrictions'
  set -l node_root (mise -C "$HOME" where node); or return
  set -lx PATH "$node_root/bin" $PATH
  NONINTERACTIVE=1 PI_DATASAFE_MODE=unrestricted PI_SKIP_VERSION_CHECK=1 command pi $argv
end

# Activate mise early so cargo/gem/npm tools are available
if command -v mise >/dev/null 2>&1
  mise activate fish --no-hook-env | source
  mise hook-env -s fish | source
  if not set -q AUBE_SHIM_DIR; or not test -x "$AUBE_SHIM_DIR/node" -a -x "$AUBE_SHIM_DIR/npm"
    if command -q aube
      aube activate fish | source
    end
  end
  if set -q AUBE_SHIM_DIR; and test -d "$AUBE_SHIM_DIR"
    set -gx PATH $AUBE_SHIM_DIR (string match -v -- $AUBE_SHIM_DIR $PATH)
  end

  function __mise_refresh_on_cd --on-variable PWD
    mise hook-env -s fish | source
  end

  set -gx PATH ~/.cargo/bin $PATH
end

if status is-interactive
  if command -v bat >/dev/null 2>&1
    set -gx MANPAGER "sh -c 'col -bx | bat -l man -p'"
    set -gx MANROFFOPT "-c"
  end
  zoxide init fish | source
  complete -c z -f -k -a "(zoxide query -l)"
  alias cd z
  abbr be "bundle exec"
  abbr cc "claude --allow-dangerously-skip-permissions"
  alias cat bat
  alias ls eza
  alias ll "eza -la"
  alias tree "eza --tree"
  fzf --fish | source
  if command -v broot >/dev/null 2>&1
    broot --print-shell-function fish | source
  end
  if command -v starship >/dev/null 2>&1
    starship init fish | source
  end
end

function mosh
  command mosh --predict=experimental $argv
end

# Optional untracked local env vars. Only use this for read-only credentials
# with no side effects, such as free keys that do not bill. Leaks of these keys
# should be a minor risk.
if test -f ~/.config/fish/private.fish
  source ~/.config/fish/private.fish
end

if set -l try_bin (command -s try)
  env SHELL=(status fish-path) "$try_bin" init ~/src/tries | source
end


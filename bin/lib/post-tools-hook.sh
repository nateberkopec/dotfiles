#!/bin/bash

set -e

completions_dir="$HOME/.config/fish/completions"
mkdir -p "$completions_dir"

mise_bin=""
if [ -x "$HOME/.local/bin/mise" ]; then
    mise_bin="$HOME/.local/bin/mise"
elif command -v mise >/dev/null 2>&1; then
    mise_bin="$(command -v mise)"
fi

mise_bin_paths=""
if [ -n "$mise_bin" ]; then
    mise_bin_paths="$("$mise_bin" --cd "$HOME" bin-paths 2>/dev/null || true)"
fi

resolve_tool() {
    local name="$1"
    if [ "$name" = "mise" ]; then
        [ -n "$mise_bin" ] || return 1
        printf '%s\n' "$mise_bin"
        return 0
    fi
    local dir
    while IFS= read -r dir; do
        if [ -n "$dir" ] && [ -x "$dir/$name" ]; then
            printf '%s\n' "$dir/$name"
            return 0
        fi
    done <<< "$mise_bin_paths"
    return 1
}

if aube_bin="$(resolve_tool aube)"; then
    "$aube_bin" activate bash >/dev/null
elif command -v aube >/dev/null 2>&1; then
    aube activate bash >/dev/null
fi

write_fish_completion() {
    local name="$1"
    shift
    local bin
    bin="$(resolve_tool "$name")" || return 0
    local tmp
    tmp="$(mktemp "$completions_dir/.$name.fish.XXXXXX")"
    if "$bin" "$@" > "$tmp" && [ -s "$tmp" ]; then
        chmod 0644 "$tmp"
        mv -f "$tmp" "$completions_dir/$name.fish"
    else
        rm -f "$tmp"
        printf 'dotfiles: failed to generate fish completions for %s\n' "$name" >&2
        return 1
    fi
}

write_fish_completion mise completion fish
write_fish_completion gh completion -s fish
write_fish_completion fnox completion fish
write_fish_completion hk completion fish
write_fish_completion gum completion fish
write_fish_completion gitleaks completion fish
write_fish_completion uv generate-shell-completion fish
write_fish_completion rg --generate complete-fish
write_fish_completion fd --gen-completions fish
write_fish_completion bat --completion fish
write_fish_completion starship completions fish
[ "$(uname -s)" = "Darwin" ] || exit 0

label="gui/$(id -u)/dev.mise.activity-recall"
launchctl print "$label" >/dev/null 2>&1 || exit 0
launchctl kickstart "$label"

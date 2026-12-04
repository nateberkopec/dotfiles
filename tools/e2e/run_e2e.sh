#!/bin/bash
set -euo pipefail

mode="${1:?usage: run_e2e.sh admin|nonadmin CHECKOUT LOG_DIR}"
source_dir="${2:?usage: run_e2e.sh admin|nonadmin CHECKOUT LOG_DIR}"
log_dir="${3:?usage: run_e2e.sh admin|nonadmin CHECKOUT LOG_DIR}"

mkdir -p "$log_dir"

case "$mode" in
  admin)
    bash tools/e2e/converge.sh "$source_dir" "$log_dir"
    bash tools/e2e/check.sh "$log_dir" "$source_dir/test/e2e"
    ;;
  nonadmin)
    username="dotfiles-ci"
    home_dir="/Users/${username}"
    staged_source="${home_dir}/.e2e-source"
    user_log_dir="${home_dir}/.e2e-logs"

    sudo rm -rf "$user_log_dir"
    sudo mkdir -p "$staged_source" "$user_log_dir"
    sudo rsync -a --delete --exclude .git "${source_dir}/" "${staged_source}/"
    sudo chown -R "${username}:staff" "$staged_source" "$user_log_dir"

    status=0
    sudo -H -u "${username}" env \
      HOME="${home_dir}" \
      USER="${username}" \
      LOGNAME="${username}" \
      PATH="${home_dir}/.homebrew/bin:${home_dir}/.local/bin:/usr/bin:/bin:/usr/sbin:/sbin" \
      GITHUB_ACTIONS="${GITHUB_ACTIONS:-true}" \
      MISE_GITHUB_TOKEN="${MISE_GITHUB_TOKEN:-}" \
      bash "${staged_source}/tools/e2e/converge.sh" "$staged_source" "$user_log_dir" || status=$?

    if [ "$status" -eq 0 ]; then
      sudo -H -u "${username}" env \
        HOME="${home_dir}" \
        USER="${username}" \
        LOGNAME="${username}" \
        PATH="${home_dir}/.homebrew/bin:${home_dir}/.local/bin:/usr/bin:/bin:/usr/sbin:/sbin" \
        GITHUB_ACTIONS="${GITHUB_ACTIONS:-true}" \
        MISE_GITHUB_TOKEN="${MISE_GITHUB_TOKEN:-}" \
        bash "${staged_source}/tools/e2e/check.sh" "$user_log_dir" "${staged_source}/test/e2e" || status=$?
    fi

    sudo rsync -a "${user_log_dir}/" "${log_dir}/"
    sudo chown -R "$(id -u):$(id -g)" "$log_dir"
    exit "$status"
    ;;
  *)
    echo "Unknown E2E user mode: $mode" >&2
    exit 1
    ;;
esac

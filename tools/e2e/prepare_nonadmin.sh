#!/bin/bash
set -euo pipefail

username="dotfiles-ci"
home_dir="/Users/${username}"

sudo rm -rf /opt/homebrew

if ! id -u "${username}" >/dev/null 2>&1; then
  next_uid="$(dscl . -list /Users UniqueID | awk '{print $2}' | sort -n | tail -1)"
  next_uid="$((next_uid + 1))"
  sudo dscl . -create "/Users/${username}"
  sudo dscl . -create "/Users/${username}" UserShell /bin/bash
  sudo dscl . -create "/Users/${username}" RealName "Dotfiles CI"
  sudo dscl . -create "/Users/${username}" UniqueID "${next_uid}"
  sudo dscl . -create "/Users/${username}" PrimaryGroupID 20
  sudo dscl . -create "/Users/${username}" NFSHomeDirectory "${home_dir}"
  sudo createhomedir -c -u "${username}" >/dev/null
fi

sudo chown -R "${username}:staff" "${home_dir}"
sudo -H -u "${username}" bash -lc '
  if id -Gn | tr " " "\n" | grep -qx admin; then
    echo "User unexpectedly has admin rights"
    exit 1
  fi
'

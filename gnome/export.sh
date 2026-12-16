#!/usr/bin/env bash
# Snapshot GNOME desktop customizations into this directory.
# Re-run after changing extensions, keybindings or panel settings, then commit.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

# User-installed extensions (from extensions.gnome.org), one UUID per line.
gnome-extensions list --user > extensions.txt

# Settings, per dconf path. Paths are listed explicitly: a full `dconf dump /`
# carries recent folders, notification history and other per-machine state.
PATHS=(
  /org/gnome/shell/                                  # extension settings, enabled list, dock favourites
  /org/gnome/desktop/interface/                      # theme, fonts, clock, dark mode
  /org/gnome/desktop/wm/                             # window keybindings and buttons
  /org/gnome/desktop/peripherals/                    # touchpad, mouse
  /org/gnome/desktop/input-sources/                  # keyboard layouts
  /org/gnome/settings-daemon/plugins/media-keys/     # custom shortcuts
  /org/gnome/mutter/                                 # edge tiling, workspaces
)
: > dconf.ini
for p in "${PATHS[@]}"; do
  printf '### %s\n' "$p" >> dconf.ini
  # Drop lines that name a local path under $HOME (last-folder-path etc).
  dconf dump "$p" | grep -v "$HOME" >> dconf.ini
done
echo "exported $(wc -l < extensions.txt) extensions, $(grep -c '^\[' dconf.ini) dconf sections"

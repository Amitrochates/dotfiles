#!/usr/bin/env bash
# Install the extensions in extensions.txt from extensions.gnome.org and load
# the settings in dconf.ini. Run inside a GNOME session; log out and back in
# afterwards (Wayland can't restart the shell in place).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
command -v gnome-extensions >/dev/null || { echo "not a GNOME system"; exit 1; }

shell=$(gnome-shell --version | grep -oE '[0-9]+' | head -1)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

while read -r uuid; do
  [ -z "$uuid" ] && continue
  if gnome-extensions info "$uuid" >/dev/null 2>&1; then
    echo "present:  $uuid"; continue
  fi
  # Ask e.g.o for the build that matches this shell version.
  url=$(curl -fsSL "https://extensions.gnome.org/extension-info/?uuid=$uuid&shell_version=$shell" \
        | python3 -c 'import sys,json; print(json.load(sys.stdin).get("download_url",""))' 2>/dev/null || true)
  if [ -z "$url" ]; then
    echo "SKIPPED:  $uuid (no build for GNOME $shell, install it by hand)"; continue
  fi
  curl -fsSL "https://extensions.gnome.org$url" -o "$tmp/ext.zip"
  gnome-extensions install --force "$tmp/ext.zip" && echo "installed: $uuid"
done < extensions.txt

# Each `### /path/` block is loaded at its own path.
awk -v d="$tmp" '/^### /{f=d "/" (++n) ".ini"; p[n]=$2; print $2 > (d "/paths"); next} {print > f}' dconf.ini
n=1
while read -r p; do
  dconf load "$p" < "$tmp/$n.ini" && echo "loaded:   $p"
  n=$((n+1))
done < "$tmp/paths"

echo "Done. Log out and back in to activate the extensions."

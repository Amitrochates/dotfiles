#!/usr/bin/env bash
# Bootstrap this machine: install dependencies, then symlink configs with GNU Stow.
# Safe to re-run — every step is idempotent.

set -euo pipefail
shopt -s nullglob dotglob   # globs match dotfiles, and vanish when empty

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PACKAGES=(zsh nvim git ssh)
# systemd ignores a drop-in directory that is itself a symlink, so this one is
# stowed with --no-folding: real directories, symlinked files.
NOFOLD_PACKAGES=(systemd)
ZSH_CUSTOM="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"

info() { printf '\033[1;34m==>\033[0m %s\n' "$1"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$1"; }

# ---------------------------------------------------------------
# 1. Dependencies
# ---------------------------------------------------------------
if ! command -v stow >/dev/null 2>&1; then
    warn "GNU Stow is not installed. Install it, then re-run this script:"
    warn "  Debian/Ubuntu: sudo apt install stow"
    warn "  macOS:         brew install stow"
    warn "  Arch:          sudo pacman -S stow"
    exit 1
fi

clone_if_missing() {
    local repo="$1" dest="$2" depth="${3:-1}"
    if [ -d "$dest" ]; then
        info "already present: ${dest/#$HOME/\~}"
    else
        info "cloning $repo"
        git clone --depth="$depth" "$repo" "$dest"
    fi
}

clone_if_missing https://github.com/ohmyzsh/ohmyzsh.git            "$HOME/.oh-my-zsh"
clone_if_missing https://github.com/romkatv/powerlevel10k.git      "$ZSH_CUSTOM/themes/powerlevel10k"
clone_if_missing https://github.com/zsh-users/zsh-autosuggestions.git \
                                                                    "$ZSH_CUSTOM/plugins/zsh-autosuggestions"
clone_if_missing https://github.com/zsh-users/zsh-syntax-highlighting.git \
                                                                    "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting"

# Everything else this config wants is declared in packages.tsv and checked at
# the end of this script — see step 5.

# ---------------------------------------------------------------
# 2. Clear conflicts
#
# Stow refuses to overwrite anything it doesn't own. Old symlinks
# from the pre-stow setup are dropped; real files are backed up.
# ---------------------------------------------------------------
# Mirrors stow's tree-folding: descend only where BOTH the package and
# $HOME have a real directory (e.g. ~/.config), so shared parents are
# never touched. Anything else is a conflict at exactly the path stow
# would want to claim.
clear_conflict() {
    local src="$1" rel="$2"
    local target="$HOME/$rel"

    if [ -L "$target" ]; then
        info "removing old symlink: ~/$rel"
        rm "$target"
    elif [ -d "$target" ] && [ -d "$src" ]; then
        local child
        for child in "$src"/*; do
            clear_conflict "$child" "$rel/$(basename "$child")"
        done
    elif [ -e "$target" ]; then
        info "backing up ~/$rel -> ~/$rel.pre-stow"
        mv "$target" "$target.pre-stow"
    fi
}

for pkg in "${PACKAGES[@]}" "${NOFOLD_PACKAGES[@]}"; do
    for item in "$DOTFILES/$pkg"/*; do
        clear_conflict "$item" "$(basename "$item")"
    done
done

# ---------------------------------------------------------------
# 3. Stow
# ---------------------------------------------------------------
info "stowing: ${PACKAGES[*]} ${NOFOLD_PACKAGES[*]}"
stow --dir="$DOTFILES" --target="$HOME" --restow "${PACKAGES[@]}"
stow --dir="$DOTFILES" --target="$HOME" --restow --no-folding "${NOFOLD_PACKAGES[@]}"
chmod 600 "$DOTFILES/ssh/.ssh/config"
command -v systemctl >/dev/null 2>&1 && systemctl --user daemon-reload 2>/dev/null || true

# ---------------------------------------------------------------
# 4. Machine-local file
# ---------------------------------------------------------------
if [ ! -f "$HOME/.zshrc.local" ]; then
    info "creating ~/.zshrc.local for machine-specific config"
    cat > "$HOME/.zshrc.local" <<'EOF'
# Machine-local zsh config — NOT tracked in ~/dotfiles.
# Sourced at the end of ~/.zshrc. Per-device paths, work hooks, secrets.
EOF
fi

# ---------------------------------------------------------------
# 5. Declared packages
#
# Report only. Installing needs sudo and a package list this script has no
# business choosing on its own — `pkg install` (a zsh function, available in
# the next shell) does that interactively.
# ---------------------------------------------------------------
MANIFEST="$DOTFILES/packages.tsv"
if [ -f "$MANIFEST" ]; then
    missing=""
    # name and bin columns of every non-comment row
    while read -r name bins; do
        found=0
        for b in $(printf '%s' "$bins" | tr ',' ' '); do
            if command -v "$b" >/dev/null 2>&1; then found=1; break; fi
        done
        [ "$found" -eq 0 ] && missing="$missing $name"
    done < <(awk 'NF && $1 !~ /^#/ { print $2, $3 }' "$MANIFEST")

    if [ -n "$missing" ]; then
        warn "declared packages not installed:$missing"
        warn "install them from a new shell with: pkg install"
    else
        info "all declared packages present"
    fi
fi

info "Done. Start a new shell, or run: exec zsh"

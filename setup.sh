#!/usr/bin/env bash
# Bootstrap this machine: install dependencies, then symlink configs with GNU Stow.
# Safe to re-run — every step is idempotent.

set -euo pipefail
shopt -s nullglob dotglob   # globs match dotfiles, and vanish when empty

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PACKAGES=(zsh nvim)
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

command -v fzf >/dev/null 2>&1 || warn "fzf not found — the fzf plugin and the git/docker pickers won't work."
command -v nvim >/dev/null 2>&1 || warn "nvim not found — the nvim package will still be linked."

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

for pkg in "${PACKAGES[@]}"; do
    for item in "$DOTFILES/$pkg"/*; do
        clear_conflict "$item" "$(basename "$item")"
    done
done

# ---------------------------------------------------------------
# 3. Stow
# ---------------------------------------------------------------
info "stowing: ${PACKAGES[*]}"
stow --dir="$DOTFILES" --target="$HOME" --restow "${PACKAGES[@]}"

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

info "Done. Start a new shell, or run: exec zsh"

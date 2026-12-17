# ---------------------------------------------------------------
#  ZSH Configuration (Oh My Zsh + Powerlevel10k + Plugins)
# ---------------------------------------------------------------

# If Zsh is not your default shell, bail early
[ -z "$ZSH_VERSION" ] && return

# -------------------------
# Oh My Zsh base directory
# -------------------------
export ZSH="$HOME/.oh-my-zsh"

# -------------------------
# Powerlevel10k Theme
# -------------------------
ZSH_THEME="powerlevel10k/powerlevel10k"

# Startup speedups
DISABLE_AUTO_UPDATE=true     # skip OMZ's git update check on startup
ZSH_DISABLE_COMPFIX=true     # skip the slow per-startup compinit security audit

# ---------------------------------------------------------------
# dotfiles drift report
#
# MUST stay above the instant prompt preamble below. p10k treats any console
# I/O *after* that preamble as a fault and replaces the prompt with a warning —
# deferring to a precmd hook does not help, because p10k re-registers its own
# precmd when ~/.p10k.zsh is sourced later in this file, so it finalizes after
# ours. Printing here, before the preamble, is plain terminal output.
#
# Just prints a cache file; `dot` (~/.zsh/functions/dotfiles.zsh) writes it.
# ---------------------------------------------------------------
if [[ -o interactive ]] && [ -z "$CURSOR_AGENT" ] && [ -z "$CLAUDECODE" ]; then
  _dot_report_file="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/report"
  if [ -s "$_dot_report_file" ]; then
    print -P "%F{yellow}⚠%f dotfiles:"
    while IFS= read -r _dot_line; do print -r -- "  $_dot_line"; done < "$_dot_report_file"
  fi
  unset _dot_report_file _dot_line
fi

# Load Powerlevel10k instant prompt (recommended by P10k)
# Speeds up shell loading
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

# -------------------------
# Oh My Zsh Plugins
# -------------------------
plugins=(
  git
  zsh-autosuggestions
  zsh-syntax-highlighting
  fzf
)

source $ZSH/oh-my-zsh.sh
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"

# -------------------------
# FZF Init (if installed)
# -------------------------fzf
# fzf installs its own completion + keybindings
[ -f ~/.fzf.zsh ] && source ~/.fzf.zsh

# Bound Ctrl-T / Alt-C to `fd` instead of fzf's built-in walker.
# The built-in walker's "follow" flag chases symlinks and can spin
# forever on loops (snap/.wine/etc), eating all RAM and a CPU core.
export FZF_CTRL_T_COMMAND='fd --type f --type d --hidden --exclude .git'
export FZF_ALT_C_COMMAND='fd --type d --hidden --exclude .git'

# -------------------------
# PATH Additions (safe minimal defaults)
# -------------------------
export PATH="$HOME/bin:$HOME/.local/bin:$PATH"
# Toolchains: set before index.zsh so its background package check sees them.
export BUN_INSTALL="$HOME/.bun"
export PATH="$BUN_INSTALL/bin:$PATH:/usr/local/go/bin"

# ---------------------------------------------------------------
# Load your custom functions, aliases, and scripts
# ---------------------------------------------------------------
# This will source: ~/dotfiles/zsh/.zsh/index.zsh (via symlink to ~/.zsh)
if [ -f "$HOME/.zsh/functions/index.zsh" ]; then
  source "$HOME/.zsh/functions/index.zsh"
fi

# ---------------------------------------------------------------
# Powerlevel10k configuration (optional)
# If your .p10k.zsh exists, load it
# ---------------------------------------------------------------
if [[ -n "$CURSOR_AGENT" ]]; then
  # Skip theme initialization for better compatibility
else
  [[ -r ~/.p10k.zsh ]] && source ~/.p10k.zsh
fi

# bun completions
[ -s "$HOME/.bun/_bun" ] && source "$HOME/.bun/_bun"


# opencode
export PATH="$HOME/.opencode/bin:$PATH"
export PATH="$PATH:$HOME/.dual-graph"

# ---------------------------------------------------------------
# Machine-local overrides (NOT tracked in dotfiles)
# ---------------------------------------------------------------
# Work setup (Eximple)
# ---------------------------------------------------------------
# sesh: guard against launching agents outside a git repo + completions
[ -f "$HOME/work/eximple-docs/shell/sesh.zsh" ] && \
  source "$HOME/work/eximple-docs/shell/sesh.zsh"

# claude-lord: workspace/feature mapping + task notes in the picker's detail pane
export CLAUDE_LORD_WORKSPACES="$HOME/work/eximple-workspaces"
export CLAUDE_LORD_TASK_CMD='awk "/^## Current state/{f=1;next} /^## /{f=0} f && NF && !/^<!--/" "$(exdoc task path {task})"'
export CLAUDE_LORD_TASK_LOG_CMD='exdoc task log {task} {msg}'

# gh account by folder: ~/work -> shlokeximpletech, elsewhere -> Amitrochates (global active)
_gh_account_by_dir() {
  if [[ $PWD == $HOME/work || $PWD == $HOME/work/* ]]; then
    [[ -z $_GH_WORK_TOKEN ]] && _GH_WORK_TOKEN=$(gh auth token --user shlokeximpletech 2>/dev/null)
    export GH_TOKEN=$_GH_WORK_TOKEN
  else
    unset GH_TOKEN
  fi
}
autoload -Uz add-zsh-hook
add-zsh-hook chpwd _gh_account_by_dir
_gh_account_by_dir

# Put per-device paths, work repos, and secrets in ~/.zshrc.local
# ---------------------------------------------------------------
[ -f "$HOME/.zshrc.local" ] && source "$HOME/.zshrc.local"

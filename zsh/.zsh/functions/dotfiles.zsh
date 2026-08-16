########################################
#         dotfiles drift check         #
########################################
# `dot` inspects this repo and reports drift. It never mutates anything on its
# own: no auto-pull (it would rewrite a live shell's config mid-session) and no
# auto-commit (`git add -A` on a dotfiles repo is how secrets get published).
#
# A background check refreshes a cached report at most once a day; new shells
# print that report and nothing else, so startup stays untouched.
#
# NOTE: every git call here uses `command git` on purpose. index.zsh wraps git
# with fzf pickers that fire on no-args, which would hang a background job.

# Resolve the repo from the ~/.zshrc symlink, so a non-standard clone still works.
_dot_root() {
  if [ -n "$DOTFILES" ]; then
    print -r -- "$DOTFILES"
    return
  fi
  local rc
  rc=$(readlink -f "$HOME/.zshrc" 2>/dev/null)
  if [ -n "$rc" ] && [ -e "$rc" ]; then
    print -r -- "${rc:h:h}"   # .../dotfiles/zsh/.zshrc -> .../dotfiles
  else
    print -r -- "$HOME/dotfiles"
  fi
}

_dot_cache_dir() { print -r -- "${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles"; }

# Collect drift as one line per problem. Empty output == in sync.
# $1 = "fetch" to refresh remote refs first (network); omit for a local-only pass.
_dot_probe() {
  local root; root=$(_dot_root)
  [ -d "$root/.git" ] || { print -r -- "not a git repo: $root"; return }

  [ "$1" = "fetch" ] && command git -C "$root" fetch -q --prune 2>/dev/null

  local branch upstream counts ahead behind
  branch=$(command git -C "$root" rev-parse --abbrev-ref HEAD 2>/dev/null)

  # Wrong branch is the quiet killer: the config keeps working, just the wrong
  # version. This is what left the machine 10 commits stale on `conflict`.
  if [ "$branch" != "main" ]; then
    print -r -- "on branch '$branch', not main -- your live config is whatever this branch holds"
  fi

  upstream=$(command git -C "$root" rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null)
  if [ -n "$upstream" ]; then
    counts=$(command git -C "$root" rev-list --left-right --count "$upstream...HEAD" 2>/dev/null)
    behind=${counts%%[[:space:]]*}
    ahead=${counts##*[[:space:]]}
    [ "${behind:-0}" -gt 0 ] && print -r -- "$behind commit(s) behind $upstream -- run \`dot sync\`"
    [ "${ahead:-0}" -gt 0 ]  && print -r -- "$ahead unpushed commit(s) on $branch -- run \`dot push\`"
  fi

  # Unpushed work on branches you are not currently standing on.
  local other n=0
  while IFS= read -r other; do
    [ -z "$other" ] && continue
    [ "$other" = "$branch" ] && continue
    if command git -C "$root" rev-parse --verify -q "origin/$other" >/dev/null 2>&1; then
      if [ "$(command git -C "$root" rev-list --count "origin/$other..$other" 2>/dev/null)" -gt 0 ]; then
        n=$((n + 1))
      fi
    fi
  done < <(command git -C "$root" for-each-ref --format='%(refname:short)' refs/heads/ 2>/dev/null)
  [ "$n" -gt 0 ] && print -r -- "$n other branch(es) have unpushed commits"

  # Lockfile called out separately from ordinary dirt: it drifts on its own
  # whenever `Lazy! sync` runs, which is an update, not a check.
  local lock="nvim/.config/nvim/lazy-lock.json"
  if ! command git -C "$root" diff --quiet -- "$lock" 2>/dev/null; then
    print -r -- "lazy-lock.json changed -- commit it, or \`dot restore\` to revert"
  fi

  local dirty
  dirty=$(command git -C "$root" status --porcelain -- . ":(exclude)$lock" 2>/dev/null | wc -l)
  [ "${dirty:-0}" -gt 0 ] && print -r -- "$dirty uncommitted change(s)"

  # Symlink drift. Clean `stow -nv` emits only its simulation-mode warning.
  if command -v stow >/dev/null 2>&1; then
    local out
    out=$(cd "$root" && stow -nv zsh nvim 2>&1 | grep -vE '^WARNING: in simulation mode')
    [ -n "$out" ] && print -r -- "symlink drift -- run \`dot relink\`"
  fi

  # Declared packages (packages.tsv). Reported here so a fresh machine surfaces
  # its gaps once a day rather than when a tool turns out to be missing.
  # `pkg` is sourced ahead of this file; installing stays an explicit command.
  if (( $+functions[_pkg_missing] )); then
    local -a pmiss
    pmiss=(${(f)"$(_pkg_missing)"})
    (( ${#pmiss} )) && \
      print -r -- "${#pmiss} declared package(s) missing (${(j:, :)pmiss}) -- run \`pkg install\`"
  fi
}

dot() {
  local root; root=$(_dot_root)
  local cache; cache=$(_dot_cache_dir)

  case "$1" in
    ""|status)
      local issues; issues=$(_dot_probe fetch)
      if [ -z "$issues" ]; then
        print -P "%F{green}✓%f dotfiles in sync"
      else
        print -P "%F{yellow}⚠%f dotfiles"
        print -r -- "$issues" | while IFS= read -r l; do print -r -- "  $l"; done
        return 1
      fi
      ;;

    check)   # quiet; refresh the cached report. used by the background job.
      mkdir -p "$cache"
      _dot_probe fetch > "$cache/report.tmp" 2>/dev/null
      mv -f "$cache/report.tmp" "$cache/report"
      : > "$cache/stamp"
      [ -s "$cache/report" ] && return 1 || return 0
      ;;

    sync)
      command git -C "$root" fetch -q --prune || return 1
      command git -C "$root" merge --ff-only @{u} || {
        print -P "%F{red}✗%f not a fast-forward -- resolve by hand in $root"
        return 1
      }
      dot relink
      print -P "%F{green}✓%f synced. new shells pick it up; \`exec zsh\` for this one"
      ;;

    relink)
      command -v stow >/dev/null 2>&1 || { print -P "%F{red}✗%f stow not installed"; return 1 }
      (cd "$root" && stow -R zsh nvim) && print -P "%F{green}✓%f relinked"
      ;;

    restore)   # put nvim plugins back on the committed pins
      command git -C "$root" checkout -- nvim/.config/nvim/lazy-lock.json
      nvim --headless "+Lazy! restore" +qa >/dev/null 2>&1
      print -P "%F{green}✓%f plugins restored to pinned commits"
      ;;

    push)
      command git -C "$root" status --short
      print -n "commit all of the above and push? [y/N] "
      local reply; read -r reply
      [ "$reply" = "y" ] || [ "$reply" = "Y" ] || { print "aborted"; return 1 }
      local msg="${2:-}"
      [ -z "$msg" ] && { print -n "message: "; read -r msg }
      [ -z "$msg" ] && { print "aborted: empty message"; return 1 }
      command git -C "$root" add -A &&
        command git -C "$root" commit -m "$msg" &&
        command git -C "$root" push
      ;;

    *)
      print "usage: dot [status|check|sync|relink|restore|push [msg]]"
      return 1
      ;;
  esac
}

# --- startup: refresh the cached report in the background --------------------
# The report is *printed* at the top of ~/.zshrc, above p10k's instant prompt
# preamble -- console I/O after that preamble triggers p10k's warning, and a
# precmd hook is not late enough (p10k re-registers its precmd when ~/.p10k.zsh
# is sourced, so it finalizes after ours). This half only writes the cache.

# Silent during init: writes to the cache, never to the tty.
_dot_schedule_refresh() {
  local cache; cache=$(_dot_cache_dir)
  local stamp="$cache/stamp"
  # Refresh at most once a day. The lockdir keeps concurrent shells to one fetch.
  if [ ! -e "$stamp" ] || [ -n "$(find "$stamp" -mtime +1 2>/dev/null)" ]; then
    mkdir -p "$cache"
    if mkdir "$cache/lock" 2>/dev/null; then
      { dot check >/dev/null 2>&1; rmdir "$cache/lock" 2>/dev/null } &!
    fi
  fi
}

# Interactive shells only, and never inside an agent/editor terminal.
if [[ -o interactive ]] && [ -z "$CURSOR_AGENT" ] && [ -z "$CLAUDECODE" ]; then
  _dot_schedule_refresh
fi

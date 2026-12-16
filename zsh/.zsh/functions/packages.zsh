########################################
#          declared packages           #
########################################
# `pkg` keeps the CLI tools this config depends on in sync across machines.
# The list lives in <repo>/packages.tsv and is tracked; this file only reads it.
#
# Nothing installs without an explicit command. Bare `pkg` reports and exits —
# same contract as `dot`, which never mutates on its own either.
#
# A package counts as installed when one of its `bin` names is on $PATH. That
# is deliberately looser than asking the package manager: nvim unpacked into
# /usr/local/bin is just as installed as nvim from apt, and this config only
# ever cares whether the command runs.

# Resolve the repo from the ~/.zshrc symlink, so a non-standard clone works.
_pkg_root() {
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

_pkg_manifest() { print -r -- "$(_pkg_root)/packages.tsv" }

# Which manifest column applies here, and which installer to drive.
# Keyed off the OS first: a Linux box that happens to have Homebrew should
# still install with apt, or you end up with two copies of everything.
_pkg_mgr() {
  if [ "$(uname -s)" = "Darwin" ]; then
    command -v brew >/dev/null 2>&1 && { print -r -- brew; return }
  fi
  command -v apt-get >/dev/null 2>&1 && { print -r -- apt;    return }
  command -v pacman  >/dev/null 2>&1 && { print -r -- pacman; return }
  command -v brew    >/dev/null 2>&1 && { print -r -- brew;   return }
  print -r -- none
}

# Column numbers in packages.tsv: group name bin apt brew pacman fallback
_pkg_col() {
  case "$(_pkg_mgr)" in
    apt)    print -r -- 4 ;;
    brew)   print -r -- 5 ;;
    pacman) print -r -- 6 ;;
    *)      print -r -- 0 ;;
  esac
}

# Manifest -> tab-separated rows, with the system column already selected:
#   group <TAB> name <TAB> bin <TAB> syspkg <TAB> fallback
_pkg_rows() {
  local m; m=$(_pkg_manifest)
  [ -f "$m" ] || return 1
  awk -v col="$(_pkg_col)" '
    NF == 0 || $1 ~ /^#/ { next }
    { print $1 "\t" $2 "\t" $3 "\t" (col > 0 ? $col : "-") "\t" $7 }
  ' "$m"
}

# $1 = comma-separated candidate binaries; success if any one resolves.
_pkg_have() {
  local b
  for b in ${(s:,:)1}; do
    command -v "$b" >/dev/null 2>&1 && return 0
  done
  return 1
}

# Names of declared packages that are not installed, one per line.
# `dot` calls this to fold packages into the startup drift report.
_pkg_missing() {
  local group name bin sys fb
  while IFS=$'\t' read -r group name bin sys fb; do
    _pkg_have "$bin" || print -r -- "$name"
  done < <(_pkg_rows)
}

# Hand raw package names to whatever manager this machine uses. Batched on
# purpose: one apt transaction, one sudo prompt.
_pkg_sys_install() {
  (( $# )) || return 0
  case "$(_pkg_mgr)" in
    apt)
      print -P "%F{blue}==>%f sudo apt-get install -y $*"
      sudo apt-get install -y "$@"
      ;;
    brew)
      print -P "%F{blue}==>%f brew install $*"
      brew install "$@"
      ;;
    pacman)
      print -P "%F{blue}==>%f sudo pacman -S --needed $*"
      sudo pacman -S --needed "$@"
      ;;
    *)
      print -P "%F{red}✗%f no supported package manager found (apt, brew, pacman)"
      return 1
      ;;
  esac
}

# $1 = name (for messages), $2 = fallback spec from the manifest.
_pkg_fallback_install() {
  local n="$1" spec="$2"
  local kind="${spec%%:*}" arg="${spec#*:}"
  case "$kind" in
    cargo)
      if command -v cargo >/dev/null 2>&1; then
        print -P "%F{blue}==>%f cargo install $arg"; cargo install "$arg"
      else
        print -P "%F{yellow}⚠%f $n needs cargo — see https://rustup.rs"; return 1
      fi
      ;;
    go)
      if command -v go >/dev/null 2>&1; then
        print -P "%F{blue}==>%f go install $arg"; go install "$arg"
      else
        print -P "%F{yellow}⚠%f $n needs go — see https://go.dev/dl/"; return 1
      fi
      ;;
    npm)
      if command -v npm >/dev/null 2>&1; then
        print -P "%F{blue}==>%f npm install -g $arg"; npm install -g "$arg"
      else
        print -P "%F{yellow}⚠%f $n needs npm"; return 1
      fi
      ;;
    uv)
      if command -v uv >/dev/null 2>&1; then
        print -P "%F{blue}==>%f uv tool install $arg"; uv tool install "$arg"
      else
        print -P "%F{yellow}⚠%f $n needs uv — install the uv row first"; return 1
      fi
      ;;
    sh)
      # Vendor install script. Shown before it runs; you confirm each one.
      print -P "%F{blue}==>%f curl -fsSL $arg | bash"
      read -q "?run it? [y/N] " || { print; return 1 }; print
      curl -fsSL "$arg" | bash
      ;;
    manual)
      print -P "%F{yellow}⚠%f $n has no scripted install here: $arg"
      return 1
      ;;
    *)
      print -P "%F{yellow}⚠%f $n: unrecognised fallback '$spec'"
      return 1
      ;;
  esac
}

# $@ = manifest names. System packages go out in one batch; anything without a
# column entry falls back individually.
_pkg_do_install() {
  local -a want sys fall seen
  want=("$@")
  local group name bin s fb

  while IFS=$'\t' read -r group name bin s fb; do
    (( ${want[(I)$name]} )) || continue
    seen+=("$name")
    if [ -n "$s" ] && [ "$s" != "-" ]; then
      sys+=("$s")
    elif [ -n "$fb" ] && [ "$fb" != "-" ]; then
      fall+=("$name=$fb")
    else
      print -P "%F{yellow}⚠%f no install recipe for $name on this system"
    fi
  done < <(_pkg_rows)

  # A name with no row is a typo or an undeclared tool — say so rather than
  # quietly installing a shorter list than was asked for.
  local rc=0 w
  for w in "${want[@]}"; do
    (( ${seen[(I)$w]} )) || {
      print -P "%F{yellow}⚠%f $w is not declared in packages.tsv — \`pkg add $w\` to add it"
      rc=1
    }
  done

  (( ${#sys} )) && { _pkg_sys_install "${sys[@]}" || rc=1 }

  local entry
  for entry in "${fall[@]}"; do
    _pkg_fallback_install "${entry%%=*}" "${entry#*=}" || rc=1
  done

  # A package that just landed under a distro-renamed binary is not usable by
  # name yet -- fix that here rather than leaving it as a README footnote.
  _pkg_shim

  return $rc
}

# Debian renames binaries to dodge collisions -- fd-find ships `fdfind`, bat
# ships `batcat` -- but everything that shells out to them (LazyVim's pickers,
# the git previews in index.zsh) asks for the upstream name and silently does
# without when it is absent. The bin column is ordered, so the first entry is
# the canonical name: if it is missing but a later alias resolves, link the
# canonical name into ~/.local/bin, which .zshrc already puts on $PATH.
#
# Idempotent, and a no-op on distros that do not rename anything.
_pkg_shim() {
  local dir="$HOME/.local/bin"
  local group name bin s fb canon alt target
  local -a names

  while IFS=$'\t' read -r group name bin s fb; do
    names=(${(s:,:)bin})
    (( ${#names} > 1 )) || continue          # nothing to disambiguate
    canon=${names[1]}
    command -v "$canon" >/dev/null 2>&1 && continue

    for alt in ${names[2,-1]}; do
      target=$(command -v "$alt" 2>/dev/null)
      [ -n "$target" ] || continue
      mkdir -p "$dir"
      ln -sf "$target" "$dir/$canon"
      print -P "%F{green}✓%f linked $canon -> $target"
      break
    done
  done < <(_pkg_rows)
}

# Executables a freshly installed system package dropped on $PATH, comma-joined.
# Used by `pkg add` to fill the `bin` column instead of guessing from the name.
_pkg_bins() {
  case "$(_pkg_mgr)" in
    apt)    dpkg -L "$1" 2>/dev/null | grep -E '^/(usr/)?(local/)?s?bin/[^/]+$' ;;
    brew)   brew list --formula "$1" 2>/dev/null | grep -E '/bin/[^/]+$' ;;
    pacman) pacman -Ql "$1" 2>/dev/null | awk '{print $2}' | grep -E '/s?bin/[^/]+$' ;;
    *)      return 1 ;;
  esac | sed 's#.*/##' | sort -u | paste -sd, -
}

# fzf over everything this system can install. The point of `pkg add` with no
# arguments: browse, pick, install, and have it declared in one step.
_pkg_browse() {
  command -v fzf >/dev/null 2>&1 || {
    print -u2 -P "%F{red}✗%f fzf is required to browse; pass names instead: pkg add <name>..."
    return 1
  }
  case "$(_pkg_mgr)" in
    apt)
      apt-cache pkgnames 2>/dev/null | sort -u |
        fzf --multi --prompt='apt > ' --header='Tab: select   Enter: install + declare' \
            --preview 'apt-cache show {} 2>/dev/null | head -40' --preview-window=right:60%
      ;;
    brew)
      brew formulae 2>/dev/null |
        fzf --multi --prompt='brew > ' --header='Tab: select   Enter: install + declare' \
            --preview 'brew info {} 2>/dev/null' --preview-window=right:60%
      ;;
    pacman)
      pacman -Slq 2>/dev/null |
        fzf --multi --prompt='pacman > ' --header='Tab: select   Enter: install + declare' \
            --preview 'pacman -Si {} 2>/dev/null' --preview-window=right:60%
      ;;
    *)
      print -u2 -P "%F{red}✗%f no supported package manager to browse"
      return 1
      ;;
  esac
}

# Install one system package and append a row for it. $2 = group (default extra).
_pkg_add_one() {
  local p="$1" grp="${2:-extra}"
  local m; m=$(_pkg_manifest)

  if awk -v n="$p" 'NF && $1 !~ /^#/ && ($2 == n || $4 == n || $5 == n || $6 == n) { f = 1 }
                    END { exit !f }' "$m"; then
    print -P "%F{yellow}⚠%f $p is already declared — skipping"
    return 0
  fi

  _pkg_sys_install "$p" || return 1

  # Meta packages (apt coreutils, pacman base-devel) ship no executables of
  # their own, so there is nothing to probe and `pkg` would call them missing
  # forever. Say so rather than silently writing a bin name that never resolves.
  local bins; bins=$(_pkg_bins "$p")
  if [ -z "$bins" ]; then
    bins="$p"
    print -P "%F{yellow}⚠%f $p installs no executable of its own — guessing bin '$p'."
    print -P "  If it is a meta package, set bin to a command it pulls in, or \`pkg rm $p\`."
  fi

  # Only the current manager's name is known for certain. The others usually
  # match, but not always (apt fd-find is brew fd) — hence the nudge below.
  local apt="$p" brew="$p" pacman="$p"
  printf '%-8s %-16s %-16s %-17s %-13s %-13s %s\n' \
    "$grp" "$p" "$bins" "$apt" "$brew" "$pacman" "-" >> "$m"

  print -P "%F{green}✓%f declared $p (group $grp, bin $bins)"
  print -P "  check the brew/pacman columns in ${m/#$HOME/~} before syncing to another OS"
}

pkg() {
  local m; m=$(_pkg_manifest)

  case "$1" in
    ""|status|list)
      [ -f "$m" ] || { print -P "%F{red}✗%f no manifest at $m"; return 1 }
      # Colour up front: `print -P` expands prompt escapes but has no printf
      # width specifiers, and `printf` has no %F{...} — so use one for each.
      local mark_ok mark_no
      mark_ok=$(print -P '%F{green}✓%f')
      mark_no=$(print -P '%F{red}✗%f')
      local group name bin s fb
      local -i nhave=0 nmiss=0
      while IFS=$'\t' read -r group name bin s fb; do
        if _pkg_have "$bin"; then
          (( nhave++ ))
          [ "$1" = list ] && printf '  %s %-16s %s\n' "$mark_ok" "$name" "$group"
        else
          (( nmiss++ ))
          printf '  %s %-16s %s\n' "$mark_no" "$name" "$group"
        fi
      done < <(_pkg_rows)

      if (( nmiss )); then
        print -P "%F{yellow}⚠%f $nmiss missing, $nhave installed — run \`pkg install\`"
        return 1
      fi
      print -P "%F{green}✓%f all $nhave declared packages installed"
      ;;

    check)   # quiet; exit status only. used by the `dot` drift report.
      local -a miss; miss=(${(f)"$(_pkg_missing)"}); miss=(${miss:#})
      (( ${#miss} )) && return 1 || return 0
      ;;

    install)
      shift
      local -a targets
      if [ "$1" = "-g" ] || [ "$1" = "--group" ]; then
        local grp="$2"
        [ -n "$grp" ] || { print -P "%F{red}✗%f usage: pkg install -g <group>"; return 1 }
        local group name bin s fb
        while IFS=$'\t' read -r group name bin s fb; do
          [ "$group" = "$grp" ] && ! _pkg_have "$bin" && targets+=("$name")
        done < <(_pkg_rows)
        (( ${#targets} )) || { print -P "%F{green}✓%f group '$grp' fully installed"; return 0 }
      elif (( $# )); then
        targets=("$@")
      else
        local -a miss; miss=(${(f)"$(_pkg_missing)"}); miss=(${miss:#})
        (( ${#miss} )) || { print -P "%F{green}✓%f nothing missing"; return 0 }
        if ! command -v fzf >/dev/null 2>&1; then
          print -r -- "missing: ${miss[*]}"
          print -r -- "install with: pkg install <name>..."
          return 1
        fi
        targets=(${(f)"$(print -rl -- "${miss[@]}" |
          fzf --multi --prompt='install > ' --header='Tab: select   Enter: install' \
              --preview "awk -v n={} 'NF && \$1 !~ /^#/ && \$2 == n' ${(q)m}" \
              --preview-window=down:3)"})
      fi
      (( ${#targets} )) || return 0
      _pkg_do_install "${targets[@]}"
      ;;

    sync)    # everything missing, no picker
      local -a miss; miss=(${(f)"$(_pkg_missing)"}); miss=(${miss:#})
      (( ${#miss} )) || { print -P "%F{green}✓%f nothing missing"; return 0 }
      _pkg_do_install "${miss[@]}"
      ;;

    add)
      shift
      local grp=extra
      if [ "$1" = "-g" ] || [ "$1" = "--group" ]; then
        grp="$2"; shift 2
      fi
      local -a names
      if (( $# )); then
        names=("$@")
      else
        names=(${(f)"$(_pkg_browse)"})
      fi
      (( ${#names} )) || return 0
      local n
      for n in "${names[@]}"; do
        _pkg_add_one "$n" "$grp" || return 1
      done
      ;;

    rm|remove)
      shift
      (( $# )) || { print -P "%F{red}✗%f usage: pkg rm <name>..."; return 1 }
      local n tmp
      for n in "$@"; do
        if ! awk -v x="$n" 'NF && $1 !~ /^#/ && $2 == x { f = 1 } END { exit !f }' "$m"; then
          print -P "%F{yellow}⚠%f $n is not declared"
          continue
        fi
        tmp="${TMPDIR:-/tmp}/pkg.$$"
        awk -v x="$n" 'NF == 0 || $1 ~ /^#/ || $2 != x' "$m" > "$tmp" && mv -f "$tmp" "$m"
        print -P "%F{green}✓%f undeclared $n (still installed — remove it by hand if you want it gone)"
      done
      ;;

    shim)    # re-run the canonical-name links over what is already installed
      _pkg_shim
      print -P "%F{green}✓%f binary names checked"
      ;;

    edit)
      ${EDITOR:-vi} "$m"
      ;;

    *)
      print -r -- "usage: pkg [status|list|install [-g GROUP|NAME...]|sync|add [-g GROUP] [NAME...]|rm NAME...|shim|check|edit]"
      return 1
      ;;
  esac
}

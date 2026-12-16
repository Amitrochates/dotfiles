# dotfiles

Personal zsh, prompt, and Neovim configuration — managed with
[GNU Stow](https://www.gnu.org/software/stow/).

Target: Linux or macOS, zsh as the login shell. Everything here is symlinked into
`$HOME`; nothing is copied, so edits to `~/.zshrc` are edits to this repo.

---

## Layout

Each top-level directory is a **stow package**. Paths inside a package mirror
their path inside `$HOME` — `zsh/.zshrc` becomes `~/.zshrc` when stowed.

| Package | Contents | Symlinked to |
|---------|----------|--------------|
| `zsh/` | `.zshrc`, `.zshenv`, `.p10k.zsh`, `.zsh/functions/` | `~/.zshrc`, `~/.p10k.zsh`, `~/.zsh/` |
| `nvim/` | `.config/nvim/` (LazyVim + `lazy-lock.json`) | `~/.config/nvim/` |
| `git/` | `.gitconfig`, `.gitconfig-work`, `.config/git/ignore` | `~/.gitconfig`, `~/.config/git/` |
| `systemd/` | claude-lord user units + drop-in (stowed `--no-folding`) | `~/.config/systemd/user/` |
| `ssh/` | `.ssh/config` (hosts and key names only, never keys) | `~/.ssh/config` |

Top-level **files** are not packages and are never symlinked — stow only sees
directories here:

| File | Purpose |
|------|---------|
| `packages.tsv` | the CLI tools this config expects, read by `pkg` (see §5) |
| `setup.sh` | one-shot bootstrap |
| `gnome/` | not stowed: `export.sh` snapshots GNOME extensions + dconf settings, `restore.sh` reinstalls them on a new machine |

**Invariant:** no tracked file may hardcode a path outside `$HOME`, or any
username. Anything machine-specific belongs in `~/.zshrc.local` (see below).

---

## 1. Prerequisites

Only four packages are needed **before** `setup.sh` — enough to get a zsh login
shell that can clone and symlink. Everything else this config wants is declared
in `packages.tsv` and installed afterwards with `pkg sync` (§5).

```sh
sudo apt install -y zsh git curl stow      # Debian / Ubuntu
brew install zsh git curl stow             # macOS
sudo pacman -S --needed zsh git curl stow  # Arch
```

`setup.sh` installs no system packages itself. It clones zsh plugins into
`$HOME`, creates the symlinks, and then **reports** which declared packages are
missing — installing them needs sudo and is left as an explicit step.

### A Nerd Font (required for the prompt)

Powerlevel10k draws its prompt with glyphs from a patched font. Without one the
prompt is full of tofu boxes — the config is fine, the font is missing.

Install [MesloLGS NF](https://github.com/romkatv/powerlevel10k#manual-font-installation)
(p10k's recommended font), then **set it as your terminal's font**. This is a
terminal-emulator setting and cannot be scripted from this repo.

### Make zsh your login shell

```sh
chsh -s "$(command -v zsh)"
```

Log out and back in for this to take effect. Verify with `echo $SHELL`.

---

## 2. Install

```sh
git clone git@github.com:Amitrochates/dotfiles.git ~/dotfiles
cd ~/dotfiles
./setup.sh
exec zsh
pkg sync        # install the declared CLI tools (needs sudo) — see §5
```

The clone location is not fixed — `setup.sh` derives it from its own path and
stow writes relative symlinks — but `~/dotfiles` is the convention used
throughout this README. If you clone elsewhere, keep the repo where it is
afterwards: moving it breaks every symlink.

`setup.sh` is idempotent; re-run it any time. It:

1. Aborts if `stow` is missing.
2. Clones Oh My Zsh, Powerlevel10k, `zsh-autosuggestions`, and
   `zsh-syntax-highlighting` if not already present.
3. Clears anything blocking a symlink — stale symlinks are removed, **real files
   are renamed to `<name>.pre-stow`**, never deleted.
4. Stows every package.
5. Creates an empty `~/.zshrc.local` if absent.
6. Reports which packages in `packages.tsv` are missing. It does not install
   them — that needs sudo, so it is left to `pkg sync` in the next shell.

First `nvim` launch after install bootstraps lazy.nvim and installs plugins at
the commits pinned in `lazy-lock.json`. This takes a minute and is normal.

---

## 3. Verify

```sh
ls -l ~/.zshrc ~/.p10k.zsh ~/.zsh ~/.config/nvim   # all four -> ~/dotfiles/...
echo $SHELL                                        # -> /usr/bin/zsh or /bin/zsh
nvim --headless "+Lazy! sync" +qa                  # plugins resolve cleanly
pkg                                                # every declared tool present
dot                                                # repo in sync with origin
```

If all four paths are symlinks pointing into `~/dotfiles`, replication worked.

---

## 4. Machine-specific config

**`~/.zshrc.local` is deliberately not tracked** and must be written per machine.
It is sourced at the very end of `.zshrc`:

```sh
[ -f "$HOME/.zshrc.local" ] && source "$HOME/.zshrc.local"
```

Put anything here that is true of one device but not the others — work-repo
hooks, absolute paths, API keys, per-machine `PATH` entries. Guard each entry so
a missing file is a silent no-op rather than a startup error:

```sh
# example: a work repo that only exists on this machine
[ -f "$HOME/work/eximple-docs/shell/sesh.zsh" ] && \
  source "$HOME/work/eximple-docs/shell/sesh.zsh"
```

If a new config line hardcodes a username or a path outside `$HOME`, it belongs
here — not in `zsh/.zshrc`.

---

## 5. Packages (`pkg`)

`packages.tsv` is the list of CLI tools this config expects. `pkg` reads it and
installs through whatever package manager the machine has — apt on
Debian/Ubuntu, brew on macOS, pacman on Arch.

```sh
pkg                    # what is declared but not installed here
pkg list               # the whole manifest, installed and not
pkg install            # fzf-pick from the missing ones, install the selection
pkg install -g nvim    # install one group (core, nvim, dev, ...)
pkg install fd jq      # install by name
pkg sync               # install everything missing, no picker
pkg add                # fzf-browse this system's packages -> install -> declare
pkg add -g dev lazygit # install and declare by name
pkg rm lazygit         # un-declare (does NOT uninstall)
pkg shim               # re-link distro-renamed binaries (see below)
pkg edit               # open packages.tsv in $EDITOR
```

`pkg add` with no arguments is the answer to "I want lazygit on this machine and
every future one": it fuzzy-searches everything apt/brew/pacman can install,
previews the package description, installs what you pick, and appends a row —
so the next machine gets it from `pkg sync`.

### The manifest

Seven whitespace-separated columns; `-` means "no entry here".

```
#group   name       bin          apt              brew      pacman      fallback
core     bat        bat,batcat   bat              bat       bat         cargo:bat
nvim     fd         fd,fdfind    fd-find          fd        fd          cargo:fd-find
nvim     c-compiler cc,gcc       build-essential  -         base-devel  manual:https://...
```

- **`bin`** is how "installed" is decided: a hit on any one of the
  comma-separated names counts. This is deliberately looser than asking the
  package manager — distros disagree on binary names (`bat` vs `batcat`,
  `fd` vs `fdfind`), and nvim unpacked into `/usr/local/bin` is as installed as
  nvim from apt. The config only ever cares whether the command runs.
- **`fallback`** is used when the column for this machine's manager is `-`.
  Forms: `cargo:CRATE`, `go:MODULE`, `npm:PACKAGE`, `manual:URL` (which only
  prints instructions — nothing is ever piped from a URL into a shell).

### Distro-renamed binaries

Debian renames some binaries to avoid collisions: `fd-find` installs `fdfind`,
`bat` installs `batcat`. Everything that shells out to them — LazyVim's pickers,
the `git diff` previews in `index.zsh` — asks for the upstream name and silently
does without when it is missing.

So the **first** entry in `bin` is treated as the canonical name. If it is absent
but a later alias resolves, `pkg` links the canonical name into `~/.local/bin`
(already on `$PATH` via `.zshrc`):

```
✓ linked fd -> /usr/bin/fdfind
```

This runs automatically after every install, and can be re-run on its own with
`pkg shim`. It is idempotent and a no-op on macOS and Arch, which don't rename
anything.

`pkg add` fills the current manager's column from what you picked and the `bin`
column from the files the package actually installed, but it can only *guess*
the other two managers by reusing the same name. That guess is usually right and
sometimes not — apt's `fd-find` is brew's `fd`. It prints a reminder to check.

Missing packages also show up once a day in the shell drift report, alongside
git drift:

```
⚠ dotfiles:
  2 commit(s) behind origin/main -- run `dot sync`
  1 declared package(s) missing (fd) -- run `pkg install`
```

Nothing is ever installed without an explicit command — `pkg` on its own only
reports, the same contract `dot` follows.

---

## 6. Staying in sync

Targets are symlinks into this repo, so a pull applies immediately:

```sh
cd ~/dotfiles && git pull      # changes are live in new shells at once
```

Push from the machine where you made the change:

```sh
cd ~/dotfiles && git add -A && git commit -m "zsh: ..." && git push
```

**Re-run `stow` only when you add a new top-level entry to a package** (e.g. a
new `zsh/.zprofile`). Files added inside an already-linked directory — such as
`zsh/.zsh/functions/` or anything under `nvim/.config/nvim/` — appear
automatically, because stow folds those directories into a single symlink.

```sh
cd ~/dotfiles && stow -R zsh nvim    # relink after adding a top-level file
```

After `:Lazy update` in Neovim, commit `lazy-lock.json` so other machines get the
same plugin commits.

---

## 7. Adding a new stow package

To track a *config* (as opposed to a CLI tool — that is `pkg add`), mirror its
`$HOME` path inside a new top-level directory, then add it to `PACKAGES` in
`setup.sh`:

```sh
mkdir -p ~/dotfiles/tmux
mv ~/.tmux.conf ~/dotfiles/tmux/.tmux.conf     # -> ~/.tmux.conf
# for XDG configs: ~/dotfiles/ghostty/.config/ghostty/config
cd ~/dotfiles && stow tmux
```

---

## 8. Common commands

```sh
stow zsh nvim          # link
stow -D zsh            # unlink (clean uninstall)
stow -R zsh            # relink
stow -nv zsh           # dry run — print actions, change nothing

dot                    # is this repo in sync with origin?
dot sync               # fast-forward and relink
pkg                    # is every declared tool installed?
pkg sync               # install whatever is missing
```

---

## 9. Troubleshooting

**`stow: WARNING! stowing zsh would cause conflicts`** — a real file already
occupies a target path. Re-run `./setup.sh`, which backs conflicts up to
`.pre-stow`, or inspect first with `stow -nv zsh`.

**Prompt shows boxes / question marks** — Nerd Font not installed or not selected
in the terminal's settings. See prerequisites.

**Recovering a config the install replaced** — look for `~/<name>.pre-stow`.
`setup.sh` never deletes a real file.

**Slow shell startup** — profile with `time zsh -i -c exit`. Expect ~1.2s, most
of it eager `nvm` init (~0.7s) and Oh My Zsh (~0.3s). Lazy-loading nvm was tried
and reverted in `397d522`.

**Neovim errors on first launch** — usually a missing C compiler for treesitter,
or no network during plugin install. Fix the prerequisite and run
`nvim --headless "+Lazy! sync" +qa`.

**`pkg` says a tool is missing but you have it** — the `bin` column lists the
wrong executable name for this OS. Add the right one: `bin` accepts a
comma-separated list and any hit counts.

**A tool is installed but something can't find it** — likely a Debian rename
(`fd` → `fdfind`). Run `pkg shim`, which links the upstream name into
`~/.local/bin`.

**`pkg install` fails with "Unable to locate package"** — the package name in
this OS's column is wrong (each distro's column is filled in independently, and
`pkg add` guesses the ones it cannot verify). Fix the row, or give it a
`fallback` recipe.

---

## Notes

**Custom shell functions** (`zsh/.zsh/functions/`): `git diff`, `git checkout`,
`git log`, `git add`, and `docker kill` drop into an `fzf` picker when run with
no arguments, and behave normally otherwise. `dot` reports repo drift
(`dotfiles.zsh`); `pkg` reports and installs declared packages (`packages.zsh`).

**Startup cost.** The Oh My Zsh auto-update check and the per-startup compinit
audit are disabled, and p10k's instant prompt is enabled. `dot` and `pkg` add
nothing measurable — both only define functions at startup, and `dot`'s drift
check runs at most once a day, in the background, into a cache file that the
next shell just prints.

**Optional tools** picked up only if present, safe to skip: nvm, bun, Go,
opencode.

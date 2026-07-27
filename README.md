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
| `zsh/` | `.zshrc`, `.p10k.zsh`, `.zsh/functions/index.zsh` | `~/.zshrc`, `~/.p10k.zsh`, `~/.zsh/` |
| `nvim/` | `.config/nvim/` (LazyVim + `lazy-lock.json`) | `~/.config/nvim/` |

**Invariant:** no tracked file may hardcode a path outside `$HOME`, or any
username. Anything machine-specific belongs in `~/.zshrc.local` (see below).

---

## 1. Prerequisites

Install these **before** running `setup.sh`. It will not install system packages
for you — it only clones zsh plugins into `$HOME`.

**Debian / Ubuntu**

```sh
sudo apt update && sudo apt install -y \
  zsh git curl stow fzf neovim ripgrep fd-find build-essential unzip
```

> On Debian/Ubuntu the `fd` binary is installed as `fdfind`. Link it so Neovim
> pickers find it: `mkdir -p ~/.local/bin && ln -sf "$(command -v fdfind)" ~/.local/bin/fd`

**macOS**

```sh
brew install zsh git curl stow fzf neovim ripgrep fd
```

**Arch**

```sh
sudo pacman -S --needed zsh git curl stow fzf neovim ripgrep fd base-devel unzip
```

### Why each is needed

| Package | Needed for | Required? |
|---------|-----------|-----------|
| `zsh` | the shell itself | yes |
| `git` | `setup.sh` clones plugins; the `git` fzf wrapper | yes |
| `stow` | creating every symlink | yes |
| `curl` | fetching fzf/tooling installers | yes |
| `fzf` | the `fzf` OMZ plugin, and the `git diff` / `docker kill` pickers | strongly recommended |
| `neovim` ≥ 0.9 | the `nvim` package (LazyVim) | only if you use nvim |
| `ripgrep`, `fd` | LazyVim's file and grep pickers | recommended |
| C compiler (`build-essential`) | LazyVim compiles treesitter parsers | recommended |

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
```

The clone location is not fixed — `setup.sh` derives it from its own path and
stow writes relative symlinks — but `~/dotfiles` is the convention used
throughout this README. If you clone elsewhere, keep the repo where it is
afterwards: moving it breaks every symlink.

`setup.sh` is idempotent; re-run it any time. It:

1. Aborts if `stow` is missing.
2. Clones Oh My Zsh, Powerlevel10k, `zsh-autosuggestions`, and
   `zsh-syntax-highlighting` if not already present.
3. Warns about missing `fzf` / `nvim` without failing.
4. Clears anything blocking a symlink — stale symlinks are removed, **real files
   are renamed to `<name>.pre-stow`**, never deleted.
5. Stows every package.
6. Creates an empty `~/.zshrc.local` if absent.

First `nvim` launch after install bootstraps lazy.nvim and installs plugins at
the commits pinned in `lazy-lock.json`. This takes a minute and is normal.

---

## 3. Verify

```sh
ls -l ~/.zshrc ~/.p10k.zsh ~/.zsh ~/.config/nvim   # all four -> ~/dotfiles/...
echo $SHELL                                        # -> /usr/bin/zsh or /bin/zsh
nvim --headless "+Lazy! sync" +qa                  # plugins resolve cleanly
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

## 5. Staying in sync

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

## 6. Adding a new package

Mirror the `$HOME` path inside a new top-level directory, then add it to
`PACKAGES` in `setup.sh`:

```sh
mkdir -p ~/dotfiles/tmux
mv ~/.tmux.conf ~/dotfiles/tmux/.tmux.conf     # -> ~/.tmux.conf
# for XDG configs: ~/dotfiles/ghostty/.config/ghostty/config
cd ~/dotfiles && stow tmux
```

---

## 7. Common commands

```sh
stow zsh nvim          # link
stow -D zsh            # unlink (clean uninstall)
stow -R zsh            # relink
stow -nv zsh           # dry run — print actions, change nothing
```

---

## 8. Troubleshooting

**`stow: WARNING! stowing zsh would cause conflicts`** — a real file already
occupies a target path. Re-run `./setup.sh`, which backs conflicts up to
`.pre-stow`, or inspect first with `stow -nv zsh`.

**Prompt shows boxes / question marks** — Nerd Font not installed or not selected
in the terminal's settings. See prerequisites.

**Recovering a config the install replaced** — look for `~/<name>.pre-stow`.
`setup.sh` never deletes a real file.

**Slow shell startup** — profile with `time zsh -i -c exit`. Expect ~0.2s.

**Neovim errors on first launch** — usually a missing C compiler for treesitter,
or no network during plugin install. Fix the prerequisite and run
`nvim --headless "+Lazy! sync" +qa`.

---

## Notes

**Custom shell functions** (`zsh/.zsh/functions/index.zsh`): `git diff` and
`docker kill` drop into an `fzf` picker when run with no arguments, and behave
normally otherwise.

**Fast startup.** The Oh My Zsh auto-update check and the per-startup compinit
audit are disabled, and p10k's instant prompt is enabled. Interactive shells
start in roughly 0.2s.

**Optional tools** picked up only if present, safe to skip: nvm, bun, Go,
opencode.

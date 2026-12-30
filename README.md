# dotfiles

Personal configuration files managed with [GNU Stow](https://www.gnu.org/software/stow/).

---

## Repository structure

```
dotfiles/
├── install.sh                  # idempotent bootstrap — run this on a fresh install
├── .gitignore
│
├── machines/
│   └── <hostname>.conf         # everything install.sh puts on that machine
│
├── services/                   # background jobs, installed by install.sh
│
├── zsh/                        # stow package → symlinks into ~
│   ├── .zshrc
│   ├── .zshenv
│   └── .zsh_aliases
│
├── git/                        # stow package → symlinks into ~
│   └── .gitconfig
│
├── ssh/                        # stow package → symlinks into ~
│   └── .ssh/
│       └── config              # SSH client config (NO keys — those stay in ~/.ssh)
│
├── kde/                        # stow package → symlinks into ~ (KDE only)
│   └── README.md               # instructions for exporting your KDE settings
│
├── tmux/                       # stow package → symlinks into ~
│   └── .config/tmux/
│       └── tmux.conf
│
└── lazygit/                    # stow package → symlinks into ~
    └── .config/lazygit/
        └── config.yml
```

Each top-level directory (except `machines/` and `services/`) is a
**Stow package**. Stow mirrors the directory tree inside each package into `$HOME`,
creating symlinks. So `dotfiles/zsh/.zshrc` becomes `~/.zshrc`.

Each machine stows only the packages in its list's `STOW` array.

---

## Fresh install — step by step

See [RUNBOOK.md](RUNBOOK.md) for the complete step-by-step setup guide.

---

## Day-to-day usage

### Making a config change

Edit the file directly — because Stow created symlinks, the file you're editing
in `~/.zshrc` **is** the file in `~/dotfiles/zsh/.zshrc`.

```bash
# Edit live
nano ~/.zshrc

# See what changed
cd ~/dotfiles && git diff

# Commit and push
git add -p && git commit -m "zsh: add alias for kubectl" && git push
```

### Adding a system package

Add it to the `APT` array in `machines/<hostname>.conf` for each machine that
should have it, then run `./install.sh --apt`.

### Adding a new Flatpak

Add its App ID to the `FLATPAKS` array in the same file, then run
`./install.sh --flatpak`.

### Re-stowing after adding new files

If you add a new config file to a package directory:

```bash
./install.sh --stow
```

### Selective bootstrap steps

```bash
./install.sh --repos     # only set up third-party apt repos
./install.sh --apt       # only install apt packages
./install.sh --flatpak   # only install Flatpaks
./install.sh --services  # only set up background services
./install.sh --devpod    # only install/configure DevPod
./install.sh --claude    # only install Claude Code
```

### Machine-specific overrides

Some settings shouldn't be the same on every machine (work email, local paths, etc.).
These files are sourced by the tracked config but are **not** committed:

| File | Purpose |
|---|---|
| `~/.zshrc.local` | Machine-specific shell config, secrets, work aliases |
| `~/.gitconfig.local` | Override name/email (e.g. work identity) |

---

## Re-running on an existing system

`install.sh` is fully idempotent — safe to re-run anytime:

```bash
cd ~/dotfiles && git pull
./install.sh
```

Stow uses `--restow` so existing symlinks are refreshed. Apt packages already
installed are skipped. Flatpaks already installed are skipped.

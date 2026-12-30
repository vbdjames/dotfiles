#!/usr/bin/env bash
# =============================================================================
# dotfiles/install.sh
# Idempotent bootstrap — safe to re-run at any time.
#
# Usage:
#   ./install.sh             # full bootstrap
#   ./install.sh --stow      # only (re)stow symlinks
#   ./install.sh --repos     # only set up third party apt repos
#   ./install.sh --apt       # only install apt packages
#   ./install.sh --flatpak   # only install Flatpaks
#   ./install.sh --services  # only set up background services
#
# What gets installed is listed per machine in machines/<hostname>.conf.
# =============================================================================

set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STOW_TARGET="$HOME"

# ── Colours ──────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
info()    { echo -e "${GREEN}[info]${NC}  $*"; }
warn()    { echo -e "${YELLOW}[warn]${NC}  $*"; }
error()   { echo -e "${RED}[error]${NC} $*" >&2; }

# ── Helpers ───────────────────────────────────────────────────────────────────
have() { command -v "$1" &>/dev/null; }

require() {
    if ! have "$1"; then
        error "Required command not found: $1"
        exit 1
    fi
}

# =============================================================================
# MACHINE LIST
# Loads machines/<hostname>.conf, the complete list for this machine.
# Containers have generated hostnames, so they use machines/devcontainer.conf.
# =============================================================================
load_machine() {
    local name conf
    name="$(hostname)"
    conf="$DOTFILES_DIR/machines/$name.conf"
    if [[ ! -f "$conf" ]] && [[ -f /.dockerenv || -f /run/.containerenv ]]; then
        conf="$DOTFILES_DIR/machines/devcontainer.conf"
    fi
    if [[ ! -f "$conf" ]]; then
        error "No install list for this machine: $conf"
        error "Create it by copying another file in machines/."
        exit 1
    fi
    REPOS=() APT=() FLATPAKS=() TOOLS=() STOW=() SERVICES=()
    # shellcheck source=/dev/null
    source "$conf"
    info "Using install list: ${conf#"$DOTFILES_DIR"/}"
}

wants_repo() { [[ " ${REPOS[*]} " == *" $1 "* ]]; }

# apt may have converted a .list file to the newer .sources format.
repo_configured() {
    [[ -f "/etc/apt/sources.list.d/$1.list" || -f "/etc/apt/sources.list.d/$1.sources" ]]
}

# =============================================================================
# THIRD PARTY REPOS
# Adds vendor apt repos for software not in the standard Ubuntu repos.
# Idempotent — skips repos that are already configured.
# Note: DisplayLink repo requires a manual step — see RUNBOOK.md.
# =============================================================================
do_third_party_repos() {
    info "Setting up third party apt repos"

    if ! have apt; then
        warn "apt not found — skipping. Not a Debian/Ubuntu based system?"
        return
    fi

    # 1Password
    if ! wants_repo 1password; then
        :
    elif ! repo_configured 1password; then
        info "  Adding 1Password repo"
        curl -sS https://downloads.1password.com/linux/keys/1password.asc \
            | sudo gpg --dearmor \
            | sudo tee /usr/share/keyrings/1password-archive-keyring.gpg > /dev/null
        echo "deb [arch=amd64 signed-by=/usr/share/keyrings/1password-archive-keyring.gpg] https://downloads.1password.com/linux/debian/amd64 stable main" \
            | sudo tee /etc/apt/sources.list.d/1password.list > /dev/null
    else
        info "  1Password repo already configured — skipping"
    fi

    # Visual Studio Code
    if ! wants_repo vscode; then
        :
    elif ! repo_configured vscode; then
        info "  Adding VS Code repo"
        curl -sS https://packages.microsoft.com/keys/microsoft.asc \
            | sudo gpg --dearmor \
            | sudo tee /usr/share/keyrings/microsoft-archive-keyring.gpg > /dev/null
        echo "deb [arch=amd64 signed-by=/usr/share/keyrings/microsoft-archive-keyring.gpg] https://packages.microsoft.com/repos/vscode stable main" \
            | sudo tee /etc/apt/sources.list.d/vscode.list > /dev/null
    else
        info "  VS Code repo already configured — skipping"
    fi

    # Google Chrome
    if ! wants_repo chrome; then
        :
    elif ! repo_configured google-chrome; then
        info "  Adding Google Chrome repo"
        curl -sS https://dl.google.com/linux/linux_signing_key.pub \
            | sudo gpg --dearmor \
            | sudo tee /usr/share/keyrings/google-chrome-keyring.gpg > /dev/null
        echo "deb [arch=amd64 signed-by=/usr/share/keyrings/google-chrome-keyring.gpg] https://dl.google.com/linux/chrome/deb/ stable main" \
            | sudo tee /etc/apt/sources.list.d/google-chrome.list > /dev/null
    else
        info "  Google Chrome repo already configured — skipping"
    fi

    # Mozilla Firefox (native deb, not snap)
    if ! wants_repo mozilla; then
        :
    elif ! repo_configured mozilla; then
        info "  Adding Mozilla repo"
        sudo install -d -m 0755 /etc/apt/keyrings
        curl -sS https://packages.mozilla.org/apt/repo-signing-key.gpg \
            | sudo tee /etc/apt/keyrings/packages.mozilla.org.asc > /dev/null
        echo "deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main" \
            | sudo tee /etc/apt/sources.list.d/mozilla.list > /dev/null
        # Pin Mozilla repo to take priority over Ubuntu's snap redirect
        echo -e "Package: *\nPin: origin packages.mozilla.org\nPin-Priority: 1000" \
            | sudo tee /etc/apt/preferences.d/mozilla > /dev/null
    else
        info "  Mozilla repo already configured — skipping"
    fi

    # Tailscale
    if ! wants_repo tailscale; then
        :
    elif ! repo_configured tailscale; then
        info "  Adding Tailscale repo"
        local codename
        codename=$(lsb_release -cs 2>/dev/null || echo "noble")
        curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/${codename}.noarmor.gpg" \
            | sudo tee /usr/share/keyrings/tailscale-archive-keyring.gpg > /dev/null
        curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/${codename}.tailscale-keyring.list" \
            | sudo tee /etc/apt/sources.list.d/tailscale.list > /dev/null
    else
        info "  Tailscale repo already configured — skipping"
    fi

    # NAPS2
    if ! wants_repo naps2; then
        :
    elif ! repo_configured naps2; then
        info "  Adding NAPS2 repo"
        sudo install -d -m 0755 /etc/apt/keyrings
        curl -fsSL https://www.naps2.com/naps2-public.pgp \
            | gpg --dearmor \
            | sudo tee /etc/apt/keyrings/naps2.gpg > /dev/null
        echo "deb [signed-by=/etc/apt/keyrings/naps2.gpg] https://downloads.naps2.com ./" \
            | sudo tee /etc/apt/sources.list.d/naps2.list > /dev/null
    else
        info "  NAPS2 repo already configured — skipping"
    fi

    info "Third party repos complete."
}

# =============================================================================
# APT PACKAGES
# Installs the packages in the machine list's APT array.
# Only runs on apt-based systems (Kubuntu etc.) — skips gracefully otherwise.
# =============================================================================
do_apt_packages() {
    info "Installing apt packages"

    if ! have apt; then
        warn "apt not found — skipping. Not a Debian/Ubuntu based system?"
        return
    fi

    if [[ ${#APT[@]} -gt 0 ]]; then
        sudo apt update -qq
        sudo apt install -y --allow-downgrades "${APT[@]}" || \
            warn "Some packages failed to install — check output above"
    fi

    info "Apt packages complete."
}

# =============================================================================
# STOW — symlink all packages into $HOME
# Each subdirectory of dotfiles/ is a stow "package".
# Stow mirrors the directory tree under the package into $STOW_TARGET.
# e.g. dotfiles/zsh/.zshrc  →  ~/.zshrc
# =============================================================================
do_stow() {
    info "Stowing dotfiles into $STOW_TARGET"
    require stow

    local pkg
    for pkg in "${STOW[@]}"; do
        if [[ -d "$DOTFILES_DIR/$pkg" ]]; then
            info "  stow: $pkg"
            stow --restow \
                 --dir="$DOTFILES_DIR" \
                 --target="$STOW_TARGET" \
                 "$pkg"
        else
            warn "  skipping $pkg (directory not found)"
        fi
    done

    info "Stow complete."

    # SSH sockets dir required by ~/.ssh/config ControlPath setting
    mkdir -p "$HOME/.ssh/sockets"
    chmod 700 "$HOME/.ssh/sockets"
    info "SSH sockets directory ready."
}

# =============================================================================
# FLATPAKS
# Installs the App IDs in the machine list's FLATPAKS array.
# Only installs missing Flatpaks; already-installed ones are skipped.
# =============================================================================
do_flatpaks() {
    info "Installing Flatpaks"
    if [[ ${#FLATPAKS[@]} -eq 0 ]]; then
        info "  none listed for this machine"
        return
    fi
    require flatpak

    # Ensure Flathub is present
    if ! flatpak remotes | grep -q flathub; then
        info "  Adding Flathub remote"
        flatpak remote-add --user --if-not-exists flathub \
            https://dl.flathub.org/repo/flathub.flatpakrepo
    fi

    # Sync Flathub metadata so package lookups work
    info "  Refreshing Flathub metadata"
    flatpak update --appstream --user -y 2>/dev/null || true

    local installed
    installed=$(flatpak list --app --columns=application 2>/dev/null)

    local app_id
    for app_id in "${FLATPAKS[@]}"; do
        if echo "$installed" | grep -qx "$app_id"; then
            info "  already installed: $app_id"
        else
            info "  installing: $app_id"
            flatpak install --user --noninteractive flathub "$app_id" || \
                warn "  failed to install $app_id — skipping"
        fi
    done

    info "Flatpaks complete."
}

# =============================================================================
# DEVPOD
# Installs the DevPod CLI binary from GitHub releases.
# Idempotent — skips if already installed.
# =============================================================================
do_devpod() {
    if have devpod; then
        info "DevPod already installed ($(devpod version 2>/dev/null || echo 'unknown version')) — skipping."
    else
        local arch
        case "$(uname -m)" in
            x86_64)  arch="amd64" ;;
            aarch64) arch="arm64" ;;
            *)
                warn "Unsupported architecture: $(uname -m) — skipping DevPod install."
                return
                ;;
        esac
        local url="https://github.com/loft-sh/devpod/releases/latest/download/devpod-linux-${arch}"
        info "  Downloading DevPod for linux-${arch}"
        curl -L -o /tmp/devpod "$url"
        sudo install -c -m 0755 /tmp/devpod /usr/local/bin/devpod
        rm -f /tmp/devpod
        info "DevPod installed: $(devpod version 2>/dev/null || echo 'ok')"
    fi
    info "Configuring DevPod Podman provider"
    if devpod provider list 2>/dev/null | grep -q "^\s*podman"; then
        info "DevPod Podman provider already configured — skipping."
        return
    fi
    local podman_path
    podman_path=$(command -v podman 2>/dev/null || true)
    if [[ -z "$podman_path" ]]; then
        warn "podman not found in PATH — skipping DevPod provider setup."
        warn "Run ./install.sh --devpod after installing podman."
        return
    fi
    devpod provider add docker --name podman -o DOCKER_PATH="$podman_path"
    info "DevPod Podman provider configured."
}

# =============================================================================
# CLAUDE CODE
# Installs the Claude Code CLI via the official installer.
# Idempotent — skips if already installed.
# =============================================================================
do_claude_code() {
    if have claude; then
        info "Claude Code already installed ($(claude --version 2>/dev/null || echo 'unknown version')) — skipping."
        return
    fi

    info "Installing Claude Code"
    curl -fsSL https://claude.ai/install.sh | bash
    info "Claude Code installed: $(claude --version 2>/dev/null || echo 'ok')"
}

# =============================================================================
# LAZYGIT
# Installs the lazygit binary from GitHub releases.
# Idempotent — skips if already installed.
# =============================================================================
do_lazygit() {
    if have lazygit; then
        info "lazygit already installed ($(lazygit --version 2>/dev/null | head -1 || echo 'unknown version')) — skipping."
        return
    fi

    local arch
    case "$(uname -m)" in
        x86_64)  arch="x86_64" ;;
        aarch64) arch="arm64" ;;
        *)
            warn "Unsupported architecture: $(uname -m) — skipping lazygit install."
            return
            ;;
    esac

    local version
    version=$(curl -fsSL https://api.github.com/repos/jesseduffield/lazygit/releases/latest \
        | grep '"tag_name"' | sed 's/.*"v\([^"]*\)".*/\1/')

    if [[ -z "$version" ]]; then
        warn "Could not determine latest lazygit version — skipping."
        return
    fi

    local url="https://github.com/jesseduffield/lazygit/releases/download/v${version}/lazygit_${version}_Linux_${arch}.tar.gz"
    info "  Downloading lazygit v${version} for Linux-${arch}"
    curl -L -o /tmp/lazygit.tar.gz "$url"
    tar -xzf /tmp/lazygit.tar.gz -C /tmp lazygit
    sudo install -c -m 0755 /tmp/lazygit /usr/local/bin/lazygit
    rm -f /tmp/lazygit.tar.gz /tmp/lazygit
    info "lazygit installed: $(lazygit --version 2>/dev/null | head -1 || echo 'ok')"
}

# =============================================================================
# TOOLS AND SERVICES
# =============================================================================
do_tools() {
    local tool
    for tool in "${TOOLS[@]}"; do
        case "$tool" in
            devpod)  do_devpod ;;
            claude)  do_claude_code ;;
            lazygit) do_lazygit ;;
            *)       warn "Unknown tool in machine list: $tool" ;;
        esac
        echo
    done
}

# Unit files are copied, not stowed, so systemd never writes into this repo.
install_user_timer() {
    local name="$1" src="$DOTFILES_DIR/services/$1"
    install -Dm644 -t "$HOME/.config/systemd/user" "$src/$name.service" "$src/$name.timer"
    systemctl --user daemon-reload
    systemctl --user enable --now "$name.timer"
}

do_services() {
    info "Setting up services"
    local service src
    for service in "${SERVICES[@]}"; do
        src="$DOTFILES_DIR/services/$service"
        info "  $service"
        case "$service" in
            auto-updates)
                sudo install -Dm644 "$src/52-auto-updates" /etc/apt/apt.conf.d/52-auto-updates
                sudo install -Dm644 "$src/overnight.conf" \
                    /etc/systemd/system/apt-daily-upgrade.timer.d/overnight.conf
                sudo systemctl daemon-reload
                sudo systemctl restart apt-daily-upgrade.timer
                ;;
            flatpak-update)
                install_user_timer flatpak-update
                ;;
            paperless-upload)
                mkdir -p "$HOME/Scans/to-paperless" "$HOME/Scans/uploaded"
                install -d -m 0700 "$HOME/.config/paperless-upload"
                install -Dm755 "$src/paperless-upload" "$HOME/.local/bin/paperless-upload"
                install_user_timer paperless-upload
                [[ -s "$HOME/.config/paperless-upload/token" ]] || \
                    warn "  Paperless API token not set — see RUNBOOK.md"
                ;;
            epson-scanner)
                # The scanner doesn't answer SANE's autodiscovery, so name it.
                local sane_conf=/etc/sane.d/epsonds.conf scanner="net EPSONFC85CC.lan"
                if [[ ! -f "$sane_conf" ]]; then
                    warn "  $sane_conf not found — is sane-utils installed?"
                elif ! grep -qxF "$scanner" "$sane_conf"; then
                    echo "$scanner" | sudo tee -a "$sane_conf" > /dev/null
                fi
                # Never overwrite NAPS2 profiles that already exist.
                local profiles="$HOME/.config/naps2/profiles.xml"
                if [[ -e "$profiles" ]]; then
                    info "  NAPS2 profiles already exist — leaving them alone"
                else
                    mkdir -p "$(dirname "$profiles")"
                    sed "s|@HOME@|$HOME|" "$src/profiles.xml" > "$profiles"
                fi
                ;;
            *)
                warn "  Unknown service in machine list: $service"
                ;;
        esac
    done
    info "Services complete."
}

# =============================================================================
# CHANGE DEFAULT SHELL TO ZSH
# Only runs if the current shell is not already zsh.
# =============================================================================
do_shell() {
    local zsh_path
    zsh_path=$(command -v zsh 2>/dev/null || true)

    if [[ -z "$zsh_path" ]]; then
        warn "zsh not found in PATH — skipping shell change."
        warn "Install zsh first (via apt or your package manager)."
        return
    fi

    if [[ "$SHELL" == "$zsh_path" ]]; then
        info "Default shell is already zsh — skipping."
    else
        info "Changing default shell to zsh ($zsh_path)"
        sudo usermod -s "$zsh_path" "$USER"
        info "Shell changed. Log out and back in for it to take effect."
    fi

    if [[ -f "$HOME/.bash_profile" ]]; then
        if grep -q "# .bash_profile" "$HOME/.bash_profile"; then
            info "Removing stock .bash_profile so zsh is used at login"
            rm "$HOME/.bash_profile"
        else
            warn ".bash_profile exists but looks customised — leaving it alone"
            warn "If zsh doesn't load at login, check ~/.bash_profile manually"
        fi
    fi
}

# =============================================================================
# MAIN
# =============================================================================
main() {
    info "dotfiles bootstrap starting"
    info "Dotfiles dir: $DOTFILES_DIR"
    echo

    # Cache sudo credentials upfront so piped commands (curl | sudo tee etc.)
    # don't fail trying to prompt for a password mid-pipe.
    if have sudo; then
        sudo -v
    fi
    echo

    case "${1:-all}" in
        all|--stow|--repos|--apt|--flatpak|--services) load_machine ;;
    esac

    case "${1:-all}" in
        --stow)      do_stow ;;
        --repos)     do_third_party_repos ;;
        --apt)       do_apt_packages ;;
        --flatpak)         do_flatpaks ;;
        --services)        do_services ;;
        --devpod)          do_devpod ;;
        --claude)          do_claude_code ;;
        --lazygit)         do_lazygit ;;
        all)
            do_third_party_repos
            echo
            do_apt_packages
            echo
            do_tools
            do_stow
            echo
            do_shell
            echo
            do_flatpaks
            echo
            do_services
            ;;
        *)
            error "Unknown option: $1"
            echo "Usage: $0 [--stow | --repos | --apt | --flatpak | --services | --devpod | --claude | --lazygit]"
            exit 1
            ;;
    esac

    echo
    info "Bootstrap complete."
}

main "${@}"

# Setup Runbook

Fresh install runbook for Ubuntu-based systems.

---

## Prerequisites

- Ubuntu-based installer USB (Ubuntu, Kubuntu, etc.)
- Internet connection
- 1Password credentials

---

## Step 1 — Install the OS

1. Boot from your Ubuntu-based installer
2. Follow the installer — set up disk, user account, timezone
3. Select **minimal installation** to keep the base clean
4. **Choose your hostname carefully.** The bootstrap uses it to find the
   machine's install list, `machines/<hostname>.conf`, and stops if there isn't
   one. Create that file first by copying another machine's.
5. Complete the install and reboot

---

## Step 2 — Initial system update

```bash
sudo apt update && sudo apt upgrade -y
sudo reboot
```

---

## Step 3 — Machine-specific pre-bootstrap steps

Some machines require manual setup before the bootstrap can run — typically a
third-party APT keyring that must be downloaded via a browser rather than curl.
Check whether your machine has any such requirements before continuing.

**sophie — DisplayLink:** The Synaptics APT repository keyring must be installed
before the bootstrap, as it requires a browser download.

1. Download the **Synaptics APT Repository** keyring from:
   https://www.synaptics.com/products/displaylink-graphics/downloads/ubuntu
2. Install it:

```bash
sudo apt install ./synaptics-repository-keyring.deb
```

**polychrest:** do [these checks](#before-installing) before installing the OS.

---

## Step 4 — Clone dotfiles via HTTPS

Clone using HTTPS for now — SSH keys will be set up via 1Password after the
bootstrap runs.

```bash
git clone https://github.com/vbdjames/dotfiles.git ~/dotfiles
cd ~/dotfiles
chmod +x install.sh
./install.sh
```

This will:

- Add the third party apt repos, apt packages, tools, config packages, Flatpaks
  and services listed in `machines/<hostname>.conf`
- Change default shell to zsh

Reboot after it completes:

```bash
sudo reboot
```

---

## Step 5 — Configure 1Password and SSH

1. Launch 1Password and sign in to your account
2. Go to **Settings → Developer → SSH Agent** and enable it
3. Add your SSH keys to 1Password
4. Switch the dotfiles remote from HTTPS to SSH:

```bash
cd ~/dotfiles
git remote set-url origin git@github.com:vbdjames/dotfiles.git
```

5. Verify SSH works:

```bash
ssh -T git@github.com
```

---

## Step 6 — Install browser extensions

**Firefox:**
- [1Password extension](https://addons.mozilla.org/en-US/firefox/addon/1password-x-password-manager/)

**Chrome:**
- [1Password extension](https://chrome.google.com/webstore/detail/1password/aeblfdkhhhdcdjpifhhbdiojplfjncoa)

---

## Step 7 — Configure Thunderbird

Thunderbird is installed as a Flatpak via `install.sh`. After launch:

1. Use the account setup wizard to add the same accounts as on your other
   computer. Each opens a sign-in window.
2. Enable unified inbox: **View → Folders → Unified Folders**

---

## Step 8 — Configure Obsidian

Obsidian is installed as a Flatpak via `install.sh`. After launch:

1. Use Obsidian Sync to add each vault:
   - Login (credentials are in 1Password)
   - Select each vault to be synced:
     - Sync all other types: ON
     - Active community plugins list: ON
     - Installed community plugins: ON
   - Close and re-open Obsidian
2. Go to **Settings → Community plugins** and turn on community plugins, then
   close and re-open Obsidian. This setting doesn't sync between computers.
3. Enable Remix Icons: Iconize → Add predefined icon pack

---

## Step 9 — KDE settings *(KDE systems only)*

Once KDE is configured to your liking, export and track the settings:

See [`kde/README.md`](kde/README.md) in the dotfiles repo for instructions.

---

## polychrest: media and scanning

HP EliteBook 850 G5, connected to the big screen by HDMI.

### Before installing

1. In the BIOS (F10 at power-on), look for **Battery Health Manager** and choose
   the option that maximizes battery health, if it's there.
2. Boot the Kubuntu 26.04 USB in its live session. Check Wi-Fi, picture and sound
   on the big screen, and playback from each streaming service in Firefox.
3. Plug in the ScanSnap S510M, open its feeder cover, and run:

```bash
sudo apt update && sudo apt install -y sane-utils
scanimage -L
```

During the install, use hostname `polychrest` and username `djames`, and require
a password to log in. Then follow Steps 2 to 8 above.

### Scanning to Paperless

1. Copy the existing Paperless admin token from `~/.zshrc.local` on the other
   laptop. Don't regenerate it, or that laptop's uploads will stop working. Save
   it on polychrest:

```bash
install -m 600 /dev/null ~/.config/paperless-upload/token
nano ~/.config/paperless-upload/token
```

2. In NAPS2, create a profile for the S510M with the SANE driver, two-sided
   feeder, 300 dpi.
3. Leave OCR off (Paperless does it) and set the profile to auto-save PDFs to
   `~/Scans/to-paperless`.

Scans upload within about three minutes and then move to `~/Scans/uploaded`.
Nothing deletes them from there. If uploads stop, check:

```bash
journalctl --user -u paperless-upload -n 20
```

### System Settings

- **Power Management, on AC power:** never sleep; turn the screen off after
  15 minutes; do nothing when the lid closes.
- **Screen Locking:** lock automatically after 15 minutes.
- **Default Applications:** Firefox as the web browser.
- **Display, lid open:** extend to the big screen, don't mirror. Then close and
  open the lid to check that both arrangements work.
- **Sound:** choose the HDMI output, and check it again with the lid closed.

Then play a video for more than 15 minutes to check that the screen stays on.

### Automatic updates

Ubuntu and vendor packages update at about 2 a.m., with a restart at 4 a.m. if one
is needed. Flatpaks update at 3 a.m., or at the next login if missed. Check with:

```bash
sudo unattended-upgrade --dry-run --debug
systemctl --user list-timers
```

lazygit isn't updated automatically.

---

## Day-to-day reference

### System update

```bash
sudo apt update && sudo apt upgrade -y
```

### Re-run dotfiles bootstrap

```bash
cd ~/dotfiles && git pull && ./install.sh
```

### Check DisplayLink *(sophie)*

```bash
systemctl status displaylink
lsmod | grep evdi
```

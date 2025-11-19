Lockard WSL 2 Guide

This guide will walk you through the comprehensive process of creating a custom, branded WSL2 (Windows Subsystem for Linux) distribution based on Zorin OS. This distribution will be tailored for Lockard LLC, providing a standardized, pre-configured command-line development environment for all users.

Following each phase in order is crucial for a successful build. This process involves preparing a build environment, extracting a "live" OS, carefully stripping it of all graphical components, injecting WSL-specific configurations and branding, and finally, packaging it into an importable file.

Phase 1: Prepare Environment in WSL2 (on Ubuntu-24.04)

This initial phase sets up your build machine, which we'll use to construct the new distribution. We are using an existing Ubuntu-24.04 WSL2 instance as our "workbench."

1.1 Open WSL2 & Create Working Directory

Open your Ubuntu-24.04 WSL2 terminal. We will create a dedicated directory in your Linux home folder to keep all build-related files (ISO, root filesystem, icons, and final packages) organized and separate from your other projects.

* **Linux workbench (fast I/O):** `~/lockard-llc` (inside your existing **Ubuntu‑24.04** WSL).
* **Windows mirror & runtime state:** `C:\lockard-llc`

  * `C:\lockard-llc\wsl` — holds the distro’s `ext4.vhdx` and your `swap.vhdx`.
  * `C:\lockard-llc\dist` — holds the distributable files you’ll ship/consume from Windows.

I’ll assume:

* **Windows user:** `<username>`
* **Linux user:** `<username>`
* **WSL build distro name:** `Ubuntu-24.04`
* **Custom distro name (registration):** `lockard-llc`

> Where your environment differs, replace those names in the commands.

---

# Lockard LLC — WSL 2 Custom Distro Build (Zorin‑based)

**Objective:** Build a lean, branded, WSL‑native CLI distro from Zorin OS 17.3 Core, package it as a `.wsl`, and install/test it—**with paths mirrored** between `~/lockard-llc` and `C:\lockard-llc`.

---

## Phase 1 — Prepare the build environment (in WSL: Ubuntu‑24.04)

### 1.1 Create the Linux working directory

```bash
# In Ubuntu-24.04 (WSL)
mkdir -p ~/lockard-llc
cd ~/lockard-llc
```

### 1.2 Install required tools

```bash
sudo apt update
sudo apt install -y squashfs-tools p7zip-full p7zip-rar wget curl jq imagemagick
```

### 1.3 Create Windows folders + (optionally) a swap VHDX (PowerShell as Admin)

```powershell
# In Windows PowerShell (Admin)
New-Item -Path "C:\lockard-llc\wsl" -ItemType Directory -Force | Out-Null
New-Item -Path "C:\lockard-llc\dist" -ItemType Directory -Force | Out-Null

# Optional: Precreate a dynamic 4GB swap VHDX (WSL can also auto-create swap)
New-VHD -Path "C:\lockard-llc\wsl\swap.vhdx" -SizeBytes 4GB -Dynamic
```

### 1.4 Create `.wslconfig` on Windows (from WSL)

```bash
cat > /mnt/c/Users/<username>/.wslconfig << 'EOF'
[wsl2]
memory=8GB
processors=4
kernelCommandLine=vsyscall=emulate
swap=4GB
swapFile=C:\\lockard-llc\\wsl\\swap.vhdx
EOF
```

> Apply changes: in **PowerShell** run `wsl --shutdown` before continuing.
> If Windows reports that sparse VHD support is currently disabled during import, either remove `sparseVhd=true` or run `wsl --manage <DistributionName> --set-sparse --allow-unsafe` after the distro registers.
> Reference for keys/casing (e.g., `swapFile`, `localhostForwarding`) and behavior. ([Microsoft Learn][1])

---

## Phase 2 — Download & extract Zorin OS root filesystem

### 2.1 Mount the ISO and unsquash rootfs

```bash
cd ~/lockard-llc
sudo wget https://distro.ibiblio.org/zorinos/17/Zorin-OS-17.3-Core-64-bit-r2.iso -O lockard-llc.iso

ISO_PATH="$HOME/lockard-llc/lockard-llc.iso"
ls -lh "$ISO_PATH"

sudo mkdir -p /mnt/lockard-llc
sudo mount -o loop "$ISO_PATH" /mnt/lockard-llc

sudo cp /mnt/lockard-llc/casper/filesystem.squashfs ~/lockard-llc/
cd ~/lockard-llc
sudo unsquashfs -d rootfs filesystem.squashfs
```

---

## Phase 3 — Customize the rootfs for WSL

### 3.1 Prepare a chroot into the extracted rootfs

```bash
# Bind mounts
sudo mount --bind /dev rootfs/dev
sudo mount --bind /dev/pts rootfs/dev/pts
sudo mount --bind /proc rootfs/proc
sudo mount --bind /sys rootfs/sys

# DNS inside chroot
sudo cp /etc/resolv.conf rootfs/etc/resolv.conf

# Enter chroot
sudo chroot rootfs /bin/bash
```

### 3.2 Strip the GUI + install CLI/WSL essentials (inside the chroot)

```bash
apt update

# Remove desktop & user apps (safe if some patterns don't exist)
apt remove --purge -y \
  snapd \
  plymouth* \
  xserver-xorg* \
  xwayland \
  gdm3 \
  gnome-shell \
  gnome-session* \
  zorin-desktop-session \
  zorin-appearance \
  zorin-exec-guard \
  network-manager \
  modemmanager \
  thunderbird* \
  libreoffice* \
  firefox* \
  cups* \
  bluetooth* \
  pulseaudio* \
  pipewire* wireplumber* xdg-desktop-portal* || true

# Remove kernel/bootloader bits for a lean WSL image
apt remove --purge -y \
  linux-image-* linux-headers-* linux-modules-* \
  grub* initramfs-tools* \
  --allow-remove-essential || true

# Clean up orphaned deps & cache
apt autoremove -y
apt clean

# CLI/WSL staples (ubuntu-wsl may not exist in Zorin; keep optional)
apt install -y wslu openssh-server curl wget git nano vim htop build-essential cron || true
apt install -y ubuntu-wsl || true
```

### 3.3 Create `/etc/wsl.conf` (inside chroot)

```bash
cat > /etc/wsl.conf << 'EOF'
[boot]
systemd=true

[automount]
enabled=true
root=/mnt/
options="metadata,uid=1000,gid=1000,umask=022,fmask=111"
mountFsTab=true

[user]
default=lockard-user

[network]
hostname=lockard-llc
generateHosts=true
generateResolvConf=true

[interop]
enabled=true
appendWindowsPath=true
EOF
```

> `systemd=true` enables services cleanly under WSL 2; `automount` options ensure sane ownership when accessing `/mnt/c`. ([Microsoft Learn][1])

### 3.4 Add the first‑run OOBE script (inside chroot)

```bash
cat > /etc/oobe.sh << 'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail

DEFAULT_GROUPS='adm,cdrom,sudo,dip,plugdev'
DEFAULT_UID='1000'
DEFAULT_USER='lockard-user'
WIN_ENV='/mnt/c/lockard-llc/secrets/keys.env'

if [ "$(id -u)" -ne 0 ]; then
  echo 'This script must run as root.' >&2
  exit 1
fi

echo '┌─────────────────────────────────────────────┐'
echo '│  Welcome to Lockard LLC WSL Distribution   │'
echo '└─────────────────────────────────────────────┘'
echo

# Create default user if missing
if id -u "$DEFAULT_USER" >/dev/null 2>&1; then
  echo '✓ Default user already exists, skipping creation'
else
  echo "Creating user: $DEFAULT_USER (uid ${DEFAULT_UID})"
  /usr/sbin/adduser --uid "$DEFAULT_UID" --disabled-password --gecos '' "$DEFAULT_USER"
  /usr/sbin/usermod -aG "$DEFAULT_GROUPS" "$DEFAULT_USER"
  echo
  echo "Please set a password for user $DEFAULT_USER:"
  passwd "$DEFAULT_USER"
fi

# Ensure SSH host keys exist (we remove any baked keys before packaging)
ssh-keygen -A || true

# --- Lockard AI CLI wiring ---
install -d -m 0755 -o "$DEFAULT_USER" -g "$DEFAULT_USER" "/home/$DEFAULT_USER/.config"
install -d -m 0755 -o "$DEFAULT_USER" -g "$DEFAULT_USER" "/home/$DEFAULT_USER/.config/lockard-llc"
install -d -m 0755 -o "$DEFAULT_USER" -g "$DEFAULT_USER" "/home/$DEFAULT_USER/.gemini"
install -d -m 0755 -o "$DEFAULT_USER" -g "$DEFAULT_USER" "/home/$DEFAULT_USER/.codex"

# Seed Codex and Gemini configs from skel if absent
if [ -f "/etc/skel/.codex/config.toml" ] && [ ! -f "/home/$DEFAULT_USER/.codex/config.toml" ]; then
  install -D -m 0644 -o "$DEFAULT_USER" -g "$DEFAULT_USER" \
    /etc/skel/.codex/config.toml "/home/$DEFAULT_USER/.codex/config.toml"
fi
if [ -f "/etc/skel/.gemini/settings.json" ] && [ ! -f "/home/$DEFAULT_USER/.gemini/settings.json" ]; then
  install -D -m 0644 -o "$DEFAULT_USER" -g "$DEFAULT_USER" \
    /etc/skel/.gemini/settings.json "/home/$DEFAULT_USER/.gemini/settings.json"
fi

# Pull keys from Windows mirror if present
if [ -f "$WIN_ENV" ]; then
  install -m 0600 -o "$DEFAULT_USER" -g "$DEFAULT_USER" \
    "$WIN_ENV" "/home/$DEFAULT_USER/.config/lockard-llc/keys.env"
  # Gemini CLI auto-load path
  ln -sf "/home/$DEFAULT_USER/.config/lockard-llc/keys.env" "/home/$DEFAULT_USER/.gemini/.env"
fi

# Ensure final ownership (covers any in-place edits)
chown -Rh "$DEFAULT_USER:$DEFAULT_USER" \
  "/home/$DEFAULT_USER/.config" \
  "/home/$DEFAULT_USER/.gemini" \
  "/home/$DEFAULT_USER/.codex"

echo
echo "✓ Codex & Gemini CLIs are wired. Provide API credentials (or use interactive login) to start."
echo "✓ Lockard LLC setup complete! You can now use 'wsl -d lockard-llc'."
EOF

chmod +x /etc/oobe.sh
```

```bash
cat >/etc/profile.d/lockard-llc-ai.sh <<'EOF'
# Load AI keys for OpenAI / Gemini / Vertex if present
for f in /etc/lockard-llc/keys.env \
         "$HOME/.config/lockard-llc/keys.env" \
         /mnt/c/lockard-llc/secrets/keys.env ; do
  [ -f "$f" ] && set -a && . "$f" && set +a
done

export OPENAI_API_KEY GEMINI_API_KEY GOOGLE_API_KEY GOOGLE_CLOUD_PROJECT GOOGLE_CLOUD_LOCATION
EOF

chmod 0644 /etc/profile.d/lockard-llc-ai.sh
```

### 3.5 Windows Terminal profile template (inside chroot)

```bash
mkdir -p /usr/lib/wsl
cat > /usr/lib/wsl/terminal.json << 'EOF'
{
  "profiles": [
    {
      "name": "Lockard LLC",
      "commandline": "wsl.exe -d lockard-llc",
      "startingDirectory": "~",
      "tabTitle": "Lockard • WSL",
      "icon": "C:\\lockard-llc\\dist\\lockard-llc.ico",
      "colorScheme": "Lockard Dark",
      "font": {
        "face": "Cascadia Code",
        "size": 11
      },
      "cursorShape": "bar",
      "antialiasingMode": "cleartype",
      "useAcrylic": true,
      "opacity": 85,
      "bellStyle": "none",
      "scrollbarState": "hidden",
      "padding": "8, 10, 8, 10"
    }
  ],

  "schemes": [
    {
      "name": "Lockard Dark",
      "background": "#0F1226",
      "foreground": "#E6EAF2",
      "black":        "#1C2033",
      "red":          "#FF6B6B",
      "green":        "#63D297",
      "yellow":       "#F6D365",
      "blue":         "#6FA8FF",
      "purple":       "#C792EA",
      "cyan":         "#6FE7E1",
      "white":        "#D2DAE6",
      "brightBlack":  "#2A2F48",
      "brightRed":    "#FF8E8E",
      "brightGreen":  "#86E3B6",
      "brightYellow": "#FFE08A",
      "brightBlue":   "#90C1FF",
      "brightPurple": "#E3B5FF",
      "brightCyan":   "#95F0EC",
      "brightWhite":  "#F1F4F9",
      "selectionBackground": "#24304A",
      "cursorColor":  "#89B4FA"
    }
  ]
}
EOF

```

> Windows Terminal reads this template during registration. Keep it valid JSON—no comments or trailing commas—or WSL will skip the profile. ([Microsoft Learn][2])

### 3.6 Mask services that conflict with WSL (inside chroot)

```bash
systemctl mask \
  systemd-resolved.service \
  systemd-networkd.service \
  NetworkManager.service \
  systemd-tmpfiles-setup.service \
  systemd-tmpfiles-clean.service \
  systemd-tmpfiles-clean.timer \
  systemd-tmpfiles-setup-dev-early.service \
  systemd-tmpfiles-setup-dev.service \
  tmp.mount || true

systemctl enable ssh.service || true
systemctl enable cron.service || true
```

> This list matches Microsoft’s systemd‑on‑WSL guidance. ([Microsoft Learn][2])

### 3.7 Security & image cleanliness (inside chroot)

```bash
# Invalidate all existing password hashes
sed -i 's/:[^:]*:/:!:/' /etc/shadow

# Reset machine-id (WSL will re-generate)
rm -f /etc/machine-id
touch /etc/machine-id

# Remove SSH host keys (our OOBE regenerates them)
rm -f /etc/ssh/ssh_host_*

# Remove resolv.conf so WSL can generate it
rm -f /etc/resolv.conf

# Purge logs + temp + apt lists
find /var/log -type f -delete
find /tmp -type f -delete
find /var/tmp -type f -delete
rm -rf /var/lib/apt/lists/*
```

> Do **not** ship `/etc/resolv.conf`; WSL generates it. ([Microsoft Learn][2])

### 3.8 Exit chroot & unmount helpers

```bash
exit   # leave chroot

cd ~/lockard-llc
sudo umount rootfs/sys
sudo umount rootfs/proc
sudo umount rootfs/dev/pts
sudo umount rootfs/dev

sudo umount /mnt/lockard-llc
```

---

## Phase 4 — Create the distribution icon

### 4.1 Generate or use a custom icon (in WSL)

```bash
cd ~/lockard-llc
CUSTOM_ICON=""

# Prefer a custom one if present (Windows Downloads)
for ext in png jpg jpeg svg; do
  if [ -f "/mnt/c/Users/<username>/Downloads/lockard-llc-icon.$ext" ]; then
    CUSTOM_ICON="/mnt/c/Users/<username>/Downloads/lockard-llc-icon.$ext"
    break
  fi
done

# Or a local custom-icon.*
if [ -z "$CUSTOM_ICON" ]; then
  for ext in png jpg jpeg svg; do
    if [ -f "custom-icon.$ext" ]; then
      CUSTOM_ICON="custom-icon.$ext"
      break
    fi
  done
fi

if [ -n "$CUSTOM_ICON" ]; then
  echo "✓ Using custom icon: $CUSTOM_ICON"
  convert "$CUSTOM_ICON" -resize 256x256 -define icon:auto-resize="256,128,64,48,32,16" lockard-llc.ico
else
  echo "Creating Lockard LLC branded icon"
  convert -size 256x256 xc:"#0084FF" \
          -fill white -gravity center \
          -pointsize 28 -annotate +0-10 "Lockard" \
          -pointsize 18 -annotate +0+15 "LLC" \
          -stroke white -strokewidth 2 \
          -fill none -draw "roundrectangle 40,40 216,216 20,20" \
          lockard-llc.ico
fi

[ -f lockard-llc.ico ] && ls -lh lockard-llc.ico
```

### 4.2 Stage the icon inside the image

```bash
sudo mkdir -p rootfs/usr/lib/wsl
sudo cp lockard-llc.ico rootfs/usr/lib/wsl/lockard-llc.ico
```

> WSL expects an `.ico` ≤10 MB; this path matches Microsoft’s examples. ([Microsoft Learn][2])

---

## Phase 5 — Add WSL metadata & package the distro

### 5.1 Add `/etc/wsl-distribution.conf` (in the extracted rootfs)

```bash
sudo tee rootfs/etc/wsl-distribution.conf >/dev/null << 'EOF'
[oobe]
command = /etc/oobe.sh
defaultUid = 1000
# Registration name shown to WSL (required for .wsl double-click installs)
defaultName = lockard-llc

[shortcut]
icon = /usr/lib/wsl/lockard-llc.ico

[windowsterminal]
ProfileTemplate = /usr/lib/wsl/terminal.json
EOF

# Ensure correct ownership and perms for both config files
sudo chown root:root rootfs/etc/wsl.conf rootfs/etc/wsl-distribution.conf
sudo chmod 0644 rootfs/etc/wsl.conf rootfs/etc/wsl-distribution.conf
```

> `oobe.defaultName` is the **WSL registration name**; `shortcut.icon` and `windowsterminal.profileTemplate` customize the Start/Terminal integration. ([Microsoft Learn][2])

### 5.2 Create the tarball (distributable)

```bash
cd ~/lockard-llc
sudo tar --numeric-owner \
  --exclude='proc/*' \
  --exclude='sys/*' \
  --exclude='dev/*' \
  --exclude='run/*' \
  --exclude='tmp/*' \
  --exclude='var/cache/apt/*' \
  --exclude='var/lib/apt/lists/*' \
  --exclude='var/log/*' \
  --exclude='boot/*' \
  --exclude='media/*' \
  --exclude='mnt/*' \
  --exclude='home/*' \
  --exclude='root/*' \
  -czf lockard-llc.tar.gz -C rootfs .
ls -lh lockard-llc.tar.gz
```

### 5.3 Make a `.wsl` and mirror artifacts to Windows

```bash
cp lockard-llc.tar.gz lockard-llc.wsl
cp -v lockard-llc.tar.gz lockard-llc.wsl lockard-llc.ico /mnt/c/lockard-llc/dist/
```

> `.wsl` is just the same (gzip) tar with a different extension; double‑clicking installs it. ([Microsoft Learn][2])

---

## Phase 6 — Install and test on Windows

### Method 1 (recommended): Direct import from `C:\`

```powershell
# PowerShell (Admin)
wsl --import lockard-llc "C:\lockard-llc\wsl" "C:\lockard-llc\dist\lockard-llc.tar.gz" --version 2
```

### Method 2: Double‑click the `.wsl`

* Open `C:\lockard-llc\dist\` in File Explorer and **double‑click** `lockard-llc.wsl`.
  (Requires `oobe.defaultName` in the image’s `/etc/wsl-distribution.conf`.) ([Microsoft Learn][2])

### Method 3 (advanced/optional): Local “online” manifest

```powershell
# PowerShell (Admin)
$TarPath     = "C:\lockard-llc\dist\lockard-llc.tar.gz"
$hash        = (Get-FileHash $TarPath -Algorithm SHA256).Hash
$TarUrl      = "file:///" + ($TarPath -replace '\\','/')

$manifest = @{
  ModernDistributions = @{
    "lockard-llc" = @(
      @{
        Name         = "lockard-llc-v1"
        Default      = $true
        FriendlyName = "Lockard LLC (Zorin-based)"
        Amd64Url     = @{ Url = $TarUrl; Sha256 = "0x$hash" }
      }
    )
  }
}

$manifestFile = "C:\lockard-llc\dist\manifest.json"
$manifest | ConvertTo-Json -Depth 5 | Out-File -Encoding ASCII $manifestFile

Set-ItemProperty -Path "HKLM:SOFTWARE\Microsoft\Windows\CurrentVersion\Lxss" `
  -Name DistributionListUrl -Value ("file:///" + ($manifestFile -replace '\\','/')) -Type String -Force

wsl --list --online
# wsl --install lockard-llc-v1
```

> WSL supports `file:///C:/...` manifests for local testing (DistributionListUrl). ([Microsoft Learn][2])

---

## Phase 7 — Post‑installation

### 7.1 Confirm version and make default (PowerShell)

```powershell
wsl --set-version lockard-llc 2     # harmless if already v2
wsl --set-default lockard-llc
```

> The swap file from `.wslconfig` is automatically used on VM start; no need to `Mount‑VHD`. Keys such as `swap`, `swapFile`, `localhostForwarding`, `debugConsole` are read on WSL VM start and require `wsl --shutdown` after edits. ([Microsoft Learn][1])

### 7.2 First run & verification (interactive)

```powershell
wsl -d lockard-llc
```

Inside the first session:

```bash
# OOBE will prompt to set the lockard-user password, then:
cat /etc/os-release         # Should show Zorin/Ubuntu base
uname -a                    # Microsoft WSL2 kernel
systemctl status            # systemd running
explorer.exe .              # Test Windows interop
```

> Terminal profile and Start shortcut are auto‑generated; your template/icon refine them. ([Microsoft Learn][2])

---

## Phase 8 — Optional cleanup (back in the Ubuntu‑24.04 workbench)

```bash
cd ~/lockard-llc
rm -f filesystem.squashfs
rm -f lockard-llc.iso
sudo rm -rf rootfs/
# If you created a desktop variant, remove it too:
sudo rm -rf rootfs-desktop/
```

---

## Path sanity checklist (quick pass)

* **Linux workbench:** `~/lockard-llc` — all heavy build steps run here (fast ext4).
* **Windows runtime state:** `C:\lockard-llc\wsl` — swap + distro `ext4.vhdx`.
* **Windows artifacts:** `C:\lockard-llc\dist` — `lockard-llc.tar.gz`, `lockard-llc.wsl`, `lockard-llc.ico`, optional `manifest.json`.
* **Global WSL config:** `C:\Users\\<username>\\.wslconfig` (edit → `wsl --shutdown` to apply). ([Microsoft Learn][1])

---

### Notes & rationale (why these exact choices fit WSL best)

* **`.wslconfig` key names and behavior** come from Microsoft’s schema (e.g., `swapFile`, `localhostForwarding`, `debugConsole`, `sparseVhd`). ([Microsoft Learn][1])
* **`/etc/wsl-distribution.conf`** drives first‑run OOBE, registers the **distro name** via `oobe.defaultName`, seeds Terminal/shortcut integration, and supports the `.wsl` double‑click installer. ([Microsoft Learn][2])
* **Masking units** avoids conflicts with WSL’s networking/resolver/tmpfiles when systemd is enabled. ([Microsoft Learn][2])
* **Do not ship `/etc/resolv.conf`**—WSL writes it. ([Microsoft Learn][2])
* **Local manifest testing** supports `file:///C:/...` URLs (WSL ≥ 2.4.4), simplifying Method 3. ([Microsoft Learn][2])

---

If you want, I can also condense this into a single **bash script for the WSL side** plus a **PowerShell script for the Windows side**, with the few variables (usernames/paths) parameterized at the top, so you can re‑run the whole build in one go.

[1]: https://learn.microsoft.com/en-us/windows/wsl/wsl-config "Advanced settings configuration in WSL | Microsoft Learn"
[2]: https://learn.microsoft.com/en-us/windows/wsl/build-custom-distro "Build a Custom Linux Distro for WSL - Windows | Microsoft Learn"

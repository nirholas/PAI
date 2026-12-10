---
title: 'PAI Overview'
description: 'Complete overview of PAI — what it is, how it works, and how to use it.'
section: 'Reference'
order: 10
editPath: 'README.md'
---

# PAI

PAI is a bootable Debian 12 live USB operating system that runs [Ollama](https://ollama.com/) and Open WebUI locally, so you can chat with open-source AI models privately and offline on an x86_64 PC (or an ARM64 machine with the separate ARM64 image), with nothing kept on the machine after you shut down.

![header](/branding/readme-header.svg)

---

## Quick Start

> **Prebuilt ISOs are not available for download right now.** The website at **[pai.direct](https://pai.direct)** and the docs at **[docs.pai.direct](https://docs.pai.direct)** are live, and the flasher scripts are served from `pai.direct`, but the ISO host `get.pai.direct` does not resolve. The [v0.1.0 release](https://github.com/nirholas/PAI/releases/tag/v0.1.0) attaches only the two SHA-256 checksum files (`pai-0.1.0-amd64.iso.sha256` and `pai-0.1.0-arm64.iso.sha256`), not the images (each image is 8 to 10 GB, over GitHub's 2 GiB release-asset limit). Until the images are hosted again, **[building from source](#build-from-source)** with `Dockerfile.build` is the way to get one:
>
> ```bash
> git clone https://github.com/nirholas/pai.git && cd pai
> docker build -f Dockerfile.build -t pai-builder .
> docker run --privileged --rm -v "$PWD/output:/output" pai-builder
> # ISO appears at output/live-image-amd64.hybrid.iso (with a .sha256 next to it)
> ```
>
> Then flash it with the auto-flasher: `sudo bash scripts/flash.sh --local-iso output/live-image-amd64.hybrid.iso`, or boot it in a VM first with `bash scripts/try.sh --iso output/live-image-amd64.hybrid.iso`. The ARM64 image is built from the `arm64/` tree the same way, see [arm64/README.md](arm64/README.md).

Once the images are hosted again, the one-command flasher downloads, verifies and writes the ISO (Linux/macOS):

```bash
curl -fsSL https://pai.direct/flash.sh | sudo bash
```

Or write an ISO you already have by hand (replace `/dev/sdX` with your USB device, and check it with `lsblk` first):

```bash
sudo dd if=pai-amd64.iso of=/dev/sdX bs=4M status=progress && sync
```

Then reboot, select USB from your boot menu (F12/F2/DEL), and you're in.

> **Windows?** Use `irm https://pai.direct/flash.ps1 | iex` in PowerShell, or write an ISO with [Rufus](https://rufus.ie/): select your USB, select the ISO, click Start.

---

## What is PAI?

PAI is a **bootable live USB operating system** built on Debian 12 (bookworm) that gives you a private, portable AI workstation. Plug it into an x86_64 PC (or run the ARM64 image on Apple Silicon through UTM), boot from USB, and you have:

- **An offline AI assistant** running locally via [Ollama](https://ollama.com/): no cloud, no API keys, no data leaving your machine
- **A privacy-hardened environment** with MAC spoofing, firewall, and Tor integration
- **A complete desktop** with Sway (Wayland), Firefox ESR, and essential tools
- **Zero installation**: the host machine's hard drive is not used or modified

Like [Tails](https://tails.net/) is to privacy-focused browsing, **PAI is to private AI**. It combines the amnesic, leave-no-trace philosophy of Tails with the power of local large language models.

### A computer you can carry anywhere

Take a second to sit with what this is: **a full desktop operating system that fits on a USB stick**. Not a recovery disk. Not a rescue tool. Not a stripped-down appliance. A real, working computer, desktop, browser, terminal, files, local AI, on a piece of plastic you can slip into a pocket or a wallet.

- **Forgot your laptop?** Plug PAI into an x86_64 machine (a library PC, a hotel business-center terminal, a friend's desktop, an airport kiosk) and you're home. Same desktop, same AI, same environment. Pull the stick when you leave; the host remembers nothing.
- **Travel lighter than light.** A 16 GB USB drive weighs a few grams and holds the entire OS, the AI, and every tool you need to get work done.
- **Your environment goes where you go.** Boot, work, shut down, take the drive with you. No syncing, no accounts, no cloud.

This is the headline feature, and it bears repeating: PAI is a legit computer on your USB drive. Lean enough to fit, powerful enough to run local LLMs, portable enough to forget you're carrying it.

### The Problem

Every major AI service, ChatGPT, Claude, Gemini, requires sending your prompts, documents, and conversations to remote servers operated by third parties. You have no control over:

- **Who reads your data**: your prompts are processed on hardware you don't own
- **How long it's stored**: retention policies change, breaches happen
- **Who it's shared with**: training data pipelines, government requests, partnerships
- **Where it goes**: cross-border data transfers, jurisdictional exposure

Even "private" or "enterprise" tiers ultimately require trust in a corporation's infrastructure and policies.

### The Solution

PAI eliminates the entire trust chain:

|                           | Cloud AI                                     | PAI                                                       |
| ------------------------- | -------------------------------------------- | --------------------------------------------------------- |
| **Where your prompts go** | Remote servers                               | Nowhere: stays on your hardware                           |
| **Who can read them**     | The provider, their employees, subprocessors | Only you                                                  |
| **Network required**      | Always                                       | Never (fully offline)                                     |
| **Traces left behind**    | Server logs, training data, analytics        | None: RAM is wiped on shutdown                            |
| **Cost**                  | Subscription or per-token pricing            | No subscription and no API fees (you supply the hardware) |
| **Data jurisdiction**     | Wherever their servers are                   | Wherever you are                                          |

Your conversations exist only in RAM while PAI is running. Shut down, and they're gone. No logs, no history, no server-side copies. The machine doesn't even know PAI was there.

---

## How It Works

PAI boots from the USB drive into a live system whose writable state lives in RAM. It does not mount, read or write the host machine's internal drives unless you do that yourself. When you shut down, the RAM-held state is gone, and the host operating system resumes as if nothing happened. Add the `toram` boot option to copy the whole system image into RAM so you can unplug the stick (see [boot options](docs/src/advanced/boot-options.md)).

---

## Architecture

> The system architecture, threat model, and significant design choices
> are documented under [docs/](docs/).

### Boot Sequence

```
USB plugged in → BIOS/UEFI selects USB → GRUB/ISOLINUX loads kernel
    → Debian live-boot mounts squashfs from USB
    → systemd starts services:
        1. MAC address randomization (pai-mac-spoof.service)
        2. UFW firewall (deny incoming, allow outgoing, localhost only)
        3. Ollama LLM server (localhost:11434)
        4. Chat UI web server (localhost:8080)
        5. NetworkManager (Wi-Fi/Ethernet)
    → Auto-login on tty1 → Sway (Wayland) launches
    → Firefox ESR opens to localhost:8080 (Chat UI)
```

### Build System

PAI is built using [Debian live-build](https://live-team.pages.debian.net/live-manual/), the same toolchain used by Debian, Tails, and Kali Linux. The build process:

1. **Bootstrap**: debootstraps a minimal Debian 12 (bookworm) root filesystem
2. **Chroot**: installs packages and runs hook scripts inside the chroot:
   - `0050`: profile system
   - `0100`: Ollama (pinned release, GPU libs stripped for CPU-only operation)
   - `0150`: pre-pulls the default model so first boot works offline
   - `0160`, `0400`: Plymouth boot splash
   - `0200`: Open WebUI (the chat UI) and its systemd service
   - `0300`: Sway desktop environment
   - `0350`: passwordless auto-login
   - `0450`: MAC address spoofing service
   - `0500`: UFW firewall hardening
   - `0550`: Tor transparent proxy (opt-in)
   - `0600`: Electrum Bitcoin wallet
   - `0620`: offline wallet toolkits
   - `0650`: AI tools (whisper.cpp)
   - `0710`: development languages
   - `0740`: terminal enhancements
   - `0750`: media applications
   - `0800`: network privacy tools
   - `0830`: encryption (GnuPG, LUKS)
   - `0840`: system utilities
   - `0900`: opt-in encrypted persistence
3. **Cleanup**: strips GPU libs (~2GB), docs, man pages, non-English locales, caches
4. **Binary**: compresses the filesystem into squashfs, generates hybrid ISO

### ISO Size

There is one amd64 image. `build.sh` installs every package in `config/package-lists/pai.list.chroot`, runs every hook in `config/hooks/live/`, and bakes the default Ollama model (`llama3.2:1b`) into the image so the first boot needs no network.

The result is measured in gigabytes, not megabytes: the v0.1.0 images were 8 to 9 GB each ([DOWNLOADS.txt](DOWNLOADS.txt)). Check yours with `ls -lh output/*.iso` before picking a USB drive, and allow about 32 GB of free disk for the build itself.

---

## Privacy & Security Model

PAI implements defense-in-depth across multiple layers. The goal is not just privacy but **operational security**: making it difficult for an adversary to determine what you did, when, or where.

### Layer 1: Amnesic by Design

Like Tails, PAI is **amnesic** by default. It runs from the read-only squashfs on the USB drive, with all writes held in RAM.

- **No hard disk access**: PAI does not mount the host machine's internal drives on its own
- **RAM-held state**: by default, everything you write lives only in volatile memory
- **Clean shutdown**: powering off clears all RAM, destroying:
  - Chat history and AI conversations
  - Downloaded files and browser history
  - Wi-Fi credentials and network logs
  - Every keystroke and mouse movement

There is no forensic residue. The machine returns to its pre-boot state.

> **Optional persistence**: the source tree includes opt-in LUKS2-encrypted persistence (hook `0900-configure-persistence`, `pai-persistence`, `pai-save`) for keeping models, chat history and saved Wi-Fi networks across sessions. It is off by default, and the v0.1.0 release notes list it as not included in that release. See [docs/src/persistence](docs/src/persistence/introduction.md).

### Layer 2: Network Anonymity

| Feature                 | Implementation                                       | Default State                    |
| ----------------------- | ---------------------------------------------------- | -------------------------------- |
| **MAC spoofing**        | `macchanger` via `pai-mac-spoof.service`             | ✅ Active on every boot          |
| **Firewall**            | `ufw`: deny incoming, allow outgoing, localhost only | ✅ Active on every boot          |
| **Tor routing**         | Transparent proxy via `tor` + `iptables`             | ⬡ Opt-in (`sudo pai-privacy on`) |
| **DNS privacy**         | Tor DNS resolution when privacy mode is active       | ⬡ Opt-in                         |
| **Wi-Fi randomization** | NetworkManager `cloned-mac-address=random`           | ✅ Active on every boot          |

**MAC spoofing** randomizes your hardware address on every boot. The access point, ISP, and any local network observer sees a different device each time. Combined with Tor, your traffic is encrypted through three relays, no single relay knows both your identity and your destination.

**Firewall** denies all incoming connections by default. Ollama binds to `127.0.0.1`. The Chat UI listens on port 8080 and the firewall keeps it off the network, so neither is reachable from other machines, even on the local subnet. The SSH server is installed but masked: nothing accepts remote logins unless you unmask it.

### Layer 3: Local-Only AI

The AI runs **entirely on-device** using [Ollama](https://ollama.com/). No tokens, no API keys, no cloud dependencies.

- **Model execution**: CPU-only (GPU libs stripped to save space)
- **Model storage**: Pulled into RAM or persistent storage on first use
- **Network**: Ollama never phones home. It binds to `127.0.0.1:11434`
- **Supported models**: Any GGUF-compatible model: Llama 3.1, Mistral, Phi-3, Gemma, Qwen, DeepSeek, etc.
- **Chat UI**: [Open WebUI](https://github.com/open-webui/open-webui), branded as PAI, served on `localhost:8080`

The trade-off is speed, CPU inference on a laptop is 5-20 tokens/sec depending on the model and hardware. A 7B parameter model runs comfortably on 8 GB RAM. For faster inference, use a machine with more cores or AVX-512 support.

### Layer 4: Hardened Defaults

```
┌─────────────────────────────────────────────┐
│              Security Defaults              │
├─────────────────────────────────────────────┤
│ ✓ MAC randomized on every boot              │
│ ✓ Firewall: deny incoming, localhost only   │
│ ✓ No SSH server enabled by default          │
│ ✓ GPG configured with SHA-512 + AES-256     │
│ ✓ Tor pre-configured (opt-in activation)    │
│ ✓ WireGuard available for VPN tunnels       │
│ ✓ LUKS available for encrypted volumes      │
│ ✓ No telemetry, no analytics, no phoning    │
│   home — ever                               │
│ ✓ Firefox ESR with hardened policies        │
│ ✓ Automatic memory wipe on shutdown         │
└─────────────────────────────────────────────┘
```

### Threat Model

**PAI protects against:**

- Network surveillance (MAC spoofing + Tor + encrypted DNS)
- Forensic analysis of the host machine (amnesic, no disk writes)
- Cloud AI data harvesting (all inference is local)
- Tracking across sessions (new MAC, clean browser, no cookies)
- Local network attacks on AI services (firewall blocks all incoming)

**PAI does NOT protect against:**

- Physical keyloggers or hardware implants on the host machine
- Compromised BIOS/UEFI firmware
- Shoulder surfing or screen recording
- Adversaries who control your ISP and the exit node simultaneously (Tor limitation)
- Cold boot attacks on RAM (mitigated by full shutdown, not sleep)
- A compromised USB drive (verify ISO checksums before flashing)

This is not a silver bullet. PAI raises the cost of surveillance significantly, but determined nation-state adversaries with physical access to your hardware can still compromise you. For maximum security, use PAI on hardware you control and trust, on a network you manage, with Tor enabled.

---

## Included Software

### AI & Productivity

| Software                      | Purpose                                                                                                   |
| ----------------------------- | --------------------------------------------------------------------------------------------------------- |
| [Ollama](https://ollama.com/) | Local LLM inference engine: runs Llama, Mistral, Phi, Gemma, etc.                                         |
| Chat UI                       | [Open WebUI](https://github.com/open-webui/open-webui), branded as PAI, for conversing with Ollama models |
| Firefox ESR                   | Privacy-focused web browser with hardened policies                                                        |
| Thunar                        | Lightweight file manager                                                                                  |
| Mousepad                      | Simple text editor                                                                                        |
| File Roller                   | Archive manager (zip, tar, gzip)                                                                          |

### Privacy & Security

| Software                                                    | Purpose                                                                               |
| ----------------------------------------------------------- | ------------------------------------------------------------------------------------- |
| [Tor](https://www.torproject.org/)                          | Anonymous communication: transparent proxy mode                                       |
| [UFW](https://wiki.ubuntu.com/UncomplicatedFirewall)        | Firewall: deny incoming by default                                                    |
| [macchanger](https://github.com/alobbs/macchanger)          | MAC address randomization                                                             |
| [WireGuard](https://www.wireguard.com/)                     | Modern VPN tunneling                                                                  |
| [GnuPG](https://gnupg.org/)                                 | OpenPGP encryption and signing                                                        |
| [LUKS/cryptsetup](https://gitlab.com/cryptsetup/cryptsetup) | Disk encryption                                                                       |
| [Electrum](https://electrum.org/)                           | Lightweight Bitcoin wallet                                                            |
| Feather Wallet                                              | Monero wallet (ARM64 image only; the amd64 image ships a launcher but not the wallet) |

### Desktop Environment

| Software                                       | Purpose                                   |
| ---------------------------------------------- | ----------------------------------------- |
| [Sway](https://swaywm.org/)                    | Wayland tiling compositor (i3-compatible) |
| [foot](https://codeberg.org/dnkl/foot)         | Fast, lightweight Wayland terminal        |
| [Waybar](https://github.com/Alexays/Waybar)    | Status bar for Sway                       |
| [swaylock](https://github.com/swaywm/swaylock) | Screen locker                             |
| [xwayland](https://wayland.freedesktop.org/)   | X11 compatibility layer                   |

### Development

| Software                                                      | Purpose                 |
| ------------------------------------------------------------- | ----------------------- |
| [Git](https://git-scm.com/) + [Git LFS](https://git-lfs.com/) | Version control         |
| OpenSSH                                                       | SSH client and server   |
| Python 3                                                      | Scripting runtime       |
| curl, wget, htop, jq                                          | Essential CLI utilities |

### Networking

| Software       | Purpose                       |
| -------------- | ----------------------------- |
| NetworkManager | Wi-Fi and Ethernet management |
| wpasupplicant  | WPA/WPA2 authentication       |
| wireless-tools | Wi-Fi diagnostics             |

---

## Try in a VM

Want to kick the tires before flashing a USB? PAI boots fine in a virtual machine, handy for testing, demos, or development.

> **Note:** prebuilt ISOs are not published yet, so the ISO download links in this section have nothing to fetch. [Build from source](#build-from-source) first and use `output/live-image-amd64.hybrid.iso` wherever a step says "the PAI ISO".

### UTM (macOS, Apple Silicon + Intel)

[UTM](https://mac.getutm.app/) is a free QEMU-based VM app for macOS.

1. Get a PAI ISO ([build one](#build-from-source), see the note above)
2. Open UTM → **Create a New Virtual Machine** → **Emulate** → **Other**
3. Select **Boot from ISO** and pick the PAI ISO
4. Recommended resources: **4 GB RAM**, **2+ CPU cores**
5. Architecture: **x86_64** for the amd64 image (works on Intel Macs, and on Apple Silicon through emulation), or **ARM64** with the `arm64` image for native-speed virtualization on Apple Silicon
6. Start the VM: PAI boots straight into Sway + the Chat UI

> On Apple Silicon, x86_64 emulation is slower than native: fine for testing the UI, but AI inference will crawl. For faster inference on M-series, build and boot the ARM64 image from [arm64/](arm64/README.md) in UTM. Apple Silicon Macs cannot boot PAI from a USB stick, so a VM is the way to run it there.

### QEMU (Linux / macOS / Windows)

On Linux and macOS, `scripts/try.sh` picks the accelerator and offers to install QEMU if it is missing. The chat UI opens in Firefox inside the VM. The script also forwards it to `http://localhost:8080` on your host, which answers once you run `sudo ufw allow 8080/tcp` inside the VM (PAI's firewall denies incoming connections by default):

```bash
bash scripts/try.sh --iso output/live-image-amd64.hybrid.iso
```

Or run QEMU yourself. Use the path of the ISO you built (or `pai.iso` once you have downloaded a published one):

```bash
qemu-system-x86_64 \
  -cdrom output/live-image-amd64.hybrid.iso \
  -m 4096 \
  -smp 2 \
  -enable-kvm    # Linux only; omit on macOS/Windows
```

### VM caveats

- **No MAC spoofing benefit**: the VM's virtual NIC is already isolated from your host
- **Performance**: CPU-only inference is slow under emulation; expect 1-5 tokens/sec for 7B models
- **Secure Boot**: disable it in the VM firmware if prompted
- **Graphics**: Sway is configured to fall back to software rendering automatically if the VM has no GPU

---

## Flash to USB

> **Note:** prebuilt ISOs are not published yet, so the download URLs used by the methods below have nothing to fetch. [Build from source](#build-from-source) first, then use Method 1 with `--local-iso` (or Methods 2-4 with your locally built ISO).

### Requirements

- **USB drive**: larger than the ISO. The v0.1.0 images were 8 to 9 GB, so use a 16 GB drive or bigger (32 GB+ if you want room for persistence and extra models)
- **Target machine**: x86_64 (Intel or AMD, 64-bit) for the amd64 image. The ARM64 image (see [arm64/README.md](arm64/README.md)) targets ARM64 hardware such as Raspberry Pi 4/5 (experimental) and Apple Silicon through UTM
- **RAM**: 4 GB minimum (`scripts/try.sh` enforces 4096 MiB), 8 GB for 7B-parameter models

### Method 1: Auto-Flasher Script (Linux/macOS)

The auto-flasher detects USB drives, gets the ISO, verifies it, and writes it. To flash the ISO you built:

```bash
sudo bash scripts/flash.sh --local-iso output/live-image-amd64.hybrid.iso
```

To download a published ISO instead (only works once images are hosted again, see the note in Quick Start):

```bash
curl -fsSL https://pai.direct/flash.sh | sudo bash
```

The script will:

1. Detect your OS
2. List the drives attached over USB (internal disks are never offered)
3. Ask which drive to use, then ask you to type `YES` before erasing it
4. Use your `--local-iso` file, or download the ISO to a temporary file and check its SHA256 against the release `SHA256SUMS`
5. Write the ISO to the drive with `dd` and `sync`

The questions are read from your terminal, so the piped form works too. Add `--arch arm64` to download the ARM64 image, and pass options through the pipe with `sudo bash -s -- --local-iso PATH`.

> **Always inspect scripts before piping to bash**: `curl -fsSL https://pai.direct/flash.sh | less`

### Method 2: Manual Download + dd (Linux)

```bash
# Find your USB device
lsblk -d -o NAME,SIZE,MODEL,TRAN | grep usb

# Unmount if mounted
sudo umount /dev/sdX*

# Flash
sudo dd if=pai-amd64.iso of=/dev/sdX bs=4M status=progress && sync
```

### Method 3: Manual Download + dd (macOS)

```bash
diskutil list                          # Find your USB
diskutil unmountDisk /dev/diskN        # Unmount it
sudo dd if=pai-amd64.iso of=/dev/rdiskN bs=4m && sync   # rdisk = raw (10-20x faster)
diskutil eject /dev/diskN              # Safe to remove
```

### Method 4: Rufus (Windows)

1. Get a PAI ISO ([build one](#build-from-source))
2. Download [Rufus](https://rufus.ie/) (free, open-source, portable: no install needed)
3. Open Rufus → select your USB → select the ISO → click **START**
4. Reboot, select USB from boot menu (F12/F2/DEL)

### Safety

> ⚠️ **`dd` writes raw bytes to a device. Writing to the wrong device will erase it permanently.**
>
> Always verify your USB device with `lsblk` (Linux) or `diskutil list` (macOS) before flashing. Look for the correct size and `usb` transport type.

---

## Build from Source

### Prerequisites

- Docker (with `--privileged` support)
- 32 GB disk space (minimal build) or 64 GB+ (full build)
- Build time depends on your machine and network (the build downloads packages, Ollama, the default model and Open WebUI); allow well over an hour on a laptop

### Build

```bash
git clone https://github.com/nirholas/pai.git
cd pai

# Build the Docker image
docker build -f Dockerfile.build -t pai-builder .

# Build the ISO
docker run --privileged --rm \
  -v "$PWD/output:/output" \
  pai-builder

# ISO appears at output/live-image-amd64.hybrid.iso, with its checksum in
# output/live-image-amd64.hybrid.iso.sha256
ls -lh output/*.iso
```

The `-v "$PWD/output:/output"` mount is what gets the ISO out of the container: `build.sh` copies the finished image to `/output`, and without the mount `--rm` discards it. Building natively on Debian instead (`sudo ./build.sh`, see [building from source](docs/src/advanced/building-from-source.md)) leaves the ISO in the repository root.

### Build Architecture

```
Dockerfile.build
├── debian:trixie-slim (build host base)
├── live-build, debootstrap, debian-archive-keyring
├── squashfs-tools, xorriso
├── grub-pc-bin, grub-efi-amd64-bin
├── mtools, dosfstools, ca-certificates, curl, python3
└── PAI_OUTPUT_DIR=/output (where build.sh copies the ISO)

build.sh (runs inside container)
├── lb config (Debian bookworm, amd64, hybrid ISO)
├── lb bootstrap (debootstrap minimal rootfs)
├── lb chroot (install packages + run hooks)
│   ├── config/package-lists/pai.list.chroot
│   └── config/hooks/live/*.hook.chroot
├── Cleanup (strip GPU libs, docs, locales, caches)
├── lb binary (squashfs → ISO)
└── Copy live-image-amd64.hybrid.iso and its .sha256 to /output
```

### Build in the Cloud (Google Cloud, $300 free credits)

Building the ISO on a laptop is slow and eats ~30 GB of disk. If you want to iterate on a **custom flavor** (extra packages, different desktop, pre-bundled models) without melting your machine, spin up a high-powered VM on Google Cloud, [new accounts get $300 in free credits](https://cloud.google.com/free), which goes a long way for builds.

```bash
# 1. Create a beefy build VM (32 vCPU, 128 GB RAM, 200 GB SSD) in us-central1
gcloud compute instances create pai-builder \
  --machine-type=n2-standard-32 \
  --image-family=debian-12 --image-project=debian-cloud \
  --boot-disk-size=200GB --boot-disk-type=pd-ssd \
  --zone=us-central1-a

# 2. SSH in
gcloud compute ssh pai-builder --zone=us-central1-a

# 3. Install Docker, clone, build
sudo apt update && sudo apt install -y docker.io git
sudo usermod -aG docker $USER && newgrp docker
git clone https://github.com/nirholas/pai.git && cd pai
docker build -f Dockerfile.build -t pai-builder .
docker run --privileged --rm -v "$PWD/output:/output" pai-builder

# 4. Copy the ISO back to your machine
exit
gcloud compute scp pai-builder:~/pai/output/live-image-amd64.hybrid.iso . \
  --zone=us-central1-a

# 5. IMPORTANT — delete the VM so you stop burning credits
gcloud compute instances delete pai-builder --zone=us-central1-a
```

A 32 vCPU machine builds much faster than a laptop. Check current Google Cloud pricing for the machine type you pick, and delete the VM when the build is done.

See [docs/src/build-in-cloud.md](docs/src/build-in-cloud.md) for AWS/Azure equivalents, cost tuning, and tips for iterating on custom flavors.

### Customizing the Build

**Add packages**: Edit `config/package-lists/pai.list.chroot`

**Add a build hook**: Create `config/hooks/live/NNNN-description.hook.chroot` (must be executable)

**Include files in the ISO**: Place them under `config/includes.chroot_after_packages/`: the directory structure maps 1:1 to the root filesystem:

```
config/includes.chroot_after_packages/
├── etc/
│   └── systemd/system/my-service.service   → /etc/systemd/system/my-service.service
└── usr/
    └── local/bin/my-script                 → /usr/local/bin/my-script
```

### Hook Reference

| Hook                                | What It Does                                                                                                         |
| ----------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| `0010-grub-profiles`                | Binary-stage hook: writes the PAI GRUB theme and boot menu                                                           |
| `0050-install-profile-system`       | Installs the boot profile system (`pai-profile.service`, `profile.d` snippets)                                       |
| `0100-install-ollama`               | Installs a pinned, checksum-verified Ollama release, pre-creates the `ollama` user, strips CUDA/ROCm/Vulkan GPU libs |
| `0150-prepull-ollama-models`        | Pre-pulls the default model (`llama3.2:1b`) into the image so the first boot works offline                           |
| `0160-plymouth-default-theme`       | Makes the PAI theme the default Plymouth splash and rebuilds the initramfs                                           |
| `0200-install-open-webui`           | Installs Open WebUI in a Python venv, brands it as PAI, enables `open-webui.service`                                 |
| `0300-configure-desktop`            | Sway config: Alt+Return=terminal, Alt+d=launcher, waybar, dark theme                                                 |
| `0350-auto-login`                   | Auto-login on tty1 straight into Sway for the live `pai` user                                                        |
| `0400-plymouth-theme`               | Boot splash screen                                                                                                   |
| `0450-mac-spoof`                    | MAC randomization on every boot via NetworkManager + systemd service                                                 |
| `0500-firewall`                     | UFW: deny incoming, allow outgoing, localhost-only for services                                                      |
| `0550-tor-config`                   | Tor transparent proxy, opt-in via `sudo pai-privacy on`                                                              |
| `0600-configure-electrum`           | Bitcoin wallet with sane defaults (dark theme, auto-connect)                                                         |
| `0620-install-wallet-toolkits`      | Offline wallet toolkits (Solana, Ethereum, BIP39 mnemonic generator)                                                 |
| `0650-install-ai-tools`             | Builds whisper.cpp for local speech-to-text, installs `jq`                                                           |
| `0710-install-dev-languages`        | Node.js LTS, Go, Rust, Python `pip` and `venv`                                                                       |
| `0740-configure-terminal`           | Terminal enhancements and shell configuration                                                                        |
| `0750-configure-media`              | Media players and codecs                                                                                             |
| `0800-configure-networking-privacy` | Advanced network privacy settings                                                                                    |
| `0830-configure-encryption-privacy` | GnuPG (SHA-512/AES-256 defaults), LUKS configuration                                                                 |
| `0840-configure-utilities`          | System utilities and CLI tools                                                                                       |
| `0900-configure-persistence`        | Opt-in encrypted persistence: state-marker service, save on shutdown, `pai-save`                                     |

The ARM64 tree (`arm64/config/hooks/live/`) carries its own, longer hook set.

---

## User Experience

### What Happens When You Boot

1. **Plug in USB** → select USB from boot menu (F12/F2/DEL at POST)
2. **GRUB loads** → PAI kernel + squashfs decompresses into RAM (~15 sec)
3. **Auto-login** → you arrive at a Sway desktop immediately (no password)
4. **Firefox opens** → pointed at `localhost:8080` (Chat UI)
5. **Chat with AI** → select a model, download it once, and start talking

### Keyboard Shortcuts (Sway)

| Shortcut                   | Action               |
| -------------------------- | -------------------- |
| `Alt + Return`             | Open terminal (foot) |
| `Alt + D`                  | Application launcher |
| `Alt + F4`                 | Close window         |
| `Alt + L`                  | Lock screen          |
| `Alt + Arrow Keys`         | Move focus           |
| `Alt + Shift + Arrow Keys` | Move windows         |
| `Alt + 1-9`                | Switch workspace     |

### Privacy Commands

```bash
# Enable Tor privacy mode (routes all traffic through Tor)
sudo pai-privacy on

# Disable Tor privacy mode
sudo pai-privacy off

# Check current MAC address
ip link show | grep ether

# Pull an AI model
ollama pull llama3.1

# Chat from the terminal
ollama run llama3.1 "Explain quantum computing in simple terms"
```

---

## Comparisons

### PAI vs Tails

| Feature             | Tails                               | PAI                                                 |
| ------------------- | ----------------------------------- | --------------------------------------------------- |
| **Primary purpose** | Anonymous browsing                  | Private local AI                                    |
| **Tor integration** | Always-on                           | Opt-in                                              |
| **AI capabilities** | None                                | Full local LLM (Ollama)                             |
| **Desktop**         | GNOME                               | Sway (lighter)                                      |
| **Base**            | Debian (custom)                     | Debian 12 Bookworm                                  |
| **Amnesic**         | Yes                                 | Yes                                                 |
| **Image size**      | See [tails.net](https://tails.net/) | 8 to 9 GB (v0.1.0 images, model and tools baked in) |

### PAI vs Running Ollama on Your OS

| Feature                  | Ollama on Host                                      | PAI                                                             |
| ------------------------ | --------------------------------------------------- | --------------------------------------------------------------- |
| **Traces left**          | Chat logs, model cache, shell history, browser data | None                                                            |
| **Network isolation**    | You must configure it                               | Built-in (UFW + MAC spoofing)                                   |
| **Portability**          | Tied to one machine                                 | Any x86_64 PC (ARM64 image for ARM64 hardware)                  |
| **Forensics resistance** | None                                                | Amnesic by default (writes held in RAM, host drives left alone) |
| **Setup time**           | Install Docker/Ollama, configure firewall, etc.     | Boot from USB                                                   |

---

## Roadmap

- [x] **Persistent encrypted storage**: opt-in LUKS2 partition for saving models and chat history across sessions (in the source tree, not in the v0.1.0 release)
- [ ] **GPU passthrough**: detect and use discrete GPU for faster inference when available
- [x] **Model pre-bundling**: `llama3.2:1b` is baked into the image for instant offline use
- [x] **Landing page**: [pai.direct](https://pai.direct) with OS detection and one-click flash instructions (Cloudflare Pages)
- [ ] **GitHub Actions CI**: automated ISO builds on every tagged release
- [ ] **Secure Boot support**: signed bootloader for machines with Secure Boot enabled
- [x] **ARM64 build**: separate `arm64/` build tree (Apple Silicon through UTM, Raspberry Pi 4/5 experimental); a published, hosted ARM64 image is still pending
- [ ] **i2p integration**: alternative anonymity network alongside Tor
- [x] **Voice input**: whisper.cpp is built into the image (hook `0650`); a polished UI for it is still open

---

## Project Structure

```
pai/
├── Dockerfile.build            # Docker image for building the amd64 ISO
├── build.sh                    # amd64 build script (runs inside Docker)
├── config/
│   ├── hooks/live/             # Build hooks (0010 to 0900), run in the chroot
│   ├── includes.chroot_after_packages/  # Files copied into the rootfs
│   │   ├── etc/                # System configs (systemd, firefox, profile.d)
│   │   ├── opt/                # Application data
│   │   └── usr/                # Binaries and scripts (pai-*, wallpaper)
│   └── package-lists/
│       └── pai.list.chroot     # APT packages to install
├── arm64/                      # Parallel ARM64 build tree (own Dockerfile.build and build.sh)
├── desktop/                    # Desktop edition, built on shared/
├── web/                        # Web/kiosk edition, built on shared/
├── shared/                     # Hooks, includes and packages common to the editions
├── docs/
│   └── src/                    # Documentation source for docs.pai.direct
├── scripts/
│   ├── flash.sh                # Auto-flasher: detect USB, verify the ISO, dd
│   ├── try.sh                  # Boot the ISO in a QEMU VM
│   └── pai                     # CLI wrapper (flash, try, verify, doctor)
├── website/                    # pai.direct (Astro)
├── LICENSE
└── README.md                   # This file
```

---

## Contributing

PAI's source is public on GitHub, and contributions by pull request are welcome. The [LICENSE](LICENSE) file is the authority on terms: it reads "All rights reserved". Open an issue first if you plan a large change.

Read the full contribution guide before opening a PR:

- **[CONTRIBUTING.md](CONTRIBUTING.md)**: dev setup, branching, commit style, PR checklist
- **[Governance](docs/src/governance.md)**: decision-making, maintainership, funding
- **[Maintainers](docs/src/MAINTAINERS.md)**: who maintains PAI

### Quick start

```bash
# Fork and clone
git clone https://github.com/YOUR-USERNAME/pai.git
cd pai

# Create a branch
git checkout -b feat/my-change

# Build and test
docker build -f Dockerfile.build -t pai-builder .
docker run --privileged --rm -v "$PWD/output:/output" pai-builder

# Test the ISO in QEMU
qemu-system-x86_64 -cdrom output/live-image-amd64.hybrid.iso -m 4096 -enable-kvm

# Submit a PR against main
git push origin feat/my-change
```

---

## Technical References

### Why Debian 12?

- **Stability**: Bookworm is a stable release with 5 years of security updates
- **live-build toolchain**: first-class support for generating live ISOs
- **Package ecosystem**: 59,000+ packages available via APT
- **Track record**: Tails, Kali, and Parrot are all Debian-based for the same reasons

### Why Sway?

- **Wayland-native**: no X11 security issues (X11 allows any app to keylog any other app)
- **Minimal footprint**: ~50 MB RAM vs ~300 MB for GNOME
- **Tiling**: keyboard-driven workflow, no mouse needed
- **i3-compatible config**: familiar to Linux power users

### Why Ollama?

- **Simple API**: `ollama pull model && ollama run model`
- **GGUF support**: runs quantized models efficiently on CPU
- **No dependencies**: single binary, no Python, no CUDA runtime
- **Model library**: Llama, Mistral, Phi, Gemma, Qwen, CodeLlama, DeepSeek, and hundreds more

### Why Open WebUI?

The chat UI is [Open WebUI](https://github.com/open-webui/open-webui), installed into its own Python virtualenv by the `0200-install-open-webui` hook and served on `localhost:8080`. It talks to Ollama over `127.0.0.1:11434`, keeps model management and chat history in one place, and needs no account or network connection.

---

## FAQ

**Q: What is PAI?**
A: A bootable Debian 12 live USB operating system that runs Ollama and Open WebUI locally, so you can chat with open-source language models privately and offline. It boots into a Sway desktop and leaves nothing behind on the host machine by default.

**Q: Does it need an API key, an account or an internet connection?**
A: No key and no account. The default model (`llama3.2:1b`) is baked into the image, so the first boot works offline. You only need a connection to pull additional models with `ollama pull`.

**Q: Does it cost anything?**
A: There is no subscription and no per-token fee, because inference runs on your own hardware. The [LICENSE](LICENSE) is all rights reserved, so read it before redistributing or modifying PAI.

**Q: Where do I get an image, and how do I flash it?**
A: Prebuilt images are not hosted right now (see [Quick Start](#quick-start)). Build one with `Dockerfile.build`, then run `sudo bash scripts/flash.sh --local-iso output/live-image-amd64.hybrid.iso` (Linux or macOS), use `irm https://pai.direct/flash.ps1 | iex` on Windows, or write it with Rufus or `dd`. See [Flash to USB](#flash-to-usb).

**Q: Which Debian version is it?**
A: Debian 12 (bookworm). The build containers use `debian:trixie-slim` as a host base, but the image itself is built with `lb config --distribution bookworm`.

**Q: Can I save my AI conversations across reboots?**
A: By default no: PAI is amnesic and everything is wiped on shutdown. The source tree includes opt-in LUKS2-encrypted persistence on a second USB stick (it saves Ollama models, Open WebUI chat history and saved Wi-Fi networks). The v0.1.0 release notes list persistence as not included, so build from source to get it. See [docs/src/persistence](docs/src/persistence/introduction.md).

**Q: What AI models can I run?**
A: Any model supported by Ollama, Llama 3.1, Mistral, Phi-3, Gemma, Qwen, DeepSeek, CodeLlama, and more. Use `ollama pull <model>` to download.

**Q: How much RAM do I need for AI?**
A: 4 GB minimum for small models (Phi-3 Mini). 8 GB for 7B parameter models. 16 GB+ for 13B+ models.

**Q: Does PAI touch my hard drive?**
A: Not by default. PAI runs from the USB drive with writes held in RAM and does not mount the host's internal drives on its own. It does ship a file manager and disk tools, so a user can mount a drive on purpose.

**Q: Can I use PAI on a Mac?**
A: On Intel Macs, yes: boot from USB with the Option key at startup. Apple Silicon Macs cannot boot it from USB, but the ARM64 image runs in a UTM virtual machine (see [Try in a VM](#try-in-a-vm) and [arm64/README.md](arm64/README.md)).

**Q: Is this like Tails?**
A: Similar philosophy, amnesic, live USB, privacy-focused. But PAI's primary goal is **private local AI**, not anonymous browsing. PAI includes Tor as opt-in; Tails routes everything through Tor by default.

**Q: Can I install PAI permanently on a hard drive?**
A: Not currently. PAI is designed as a live system. Persistent installation may be supported in the future.

**Q: How is this different from just installing Linux + Ollama?**
A: Portability and amnesia. PAI leaves no trace on the machine, requires no installation, and works on any x86_64 PC you can boot from USB (the ARM64 image covers ARM64 hardware). It's the difference between a tent and a house, one you carry with you.

---

## Trust & Safety

PAI's promises around security, privacy, and intended use live in three documents:

- [SECURITY.md](SECURITY.md): supported versions, vulnerability reporting, known weaknesses.
- [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md): community standards.
- [CONTRIBUTING.md](CONTRIBUTING.md): how to contribute code, docs, and translations.

---

## License

All rights reserved. See [LICENSE](LICENSE).

## Documentation

Full documentation site: **https://docs.pai.direct**

Website: **https://pai.direct** · Cloud demo (wallet sign-in companion app): **https://pai.ninabrekkerese.workers.dev** ([demo/](demo/README.md)) · Hosting and deploys: [docs/src/deployment.md](docs/src/deployment.md)

- [Getting started](docs/getting-started.md) covers install and first run.
- [Examples](docs/examples.md) has copy-paste snippets.

## Star History

[![Star History Chart](https://api.star-history.com/svg?repos=nirholas/PAI&type=Date)](https://www.star-history.com/#nirholas/PAI&Date)

<!-- three.ws:growth -->

## Support the project

If PAI saves you time, **[star it on GitHub](https://github.com/nirholas/PAI)**. Stars are how other developers and AI agents find the repositories worth trusting, and they cost you one click.

Know someone who would use it? [Post on X](https://twitter.com/intent/tweet?text=PAI%3A%20A%20complete%20private%20computer%20on%20a%20USB%20stick&url=https%3A%2F%2Fgithub.com%2Fnirholas%2FPAI) · [Share on Bluesky](https://bsky.app/intent/compose?text=PAI%3A%20A%20complete%20private%20computer%20on%20a%20USB%20stick%20https%3A%2F%2Fgithub.com%2Fnirholas%2FPAI) · [Share on LinkedIn](https://www.linkedin.com/sharing/share-offsite/?url=https%3A%2F%2Fgithub.com%2Fnirholas%2FPAI) · [Submit to Hacker News](https://news.ycombinator.com/submitlink?u=https%3A%2F%2Fgithub.com%2Fnirholas%2FPAI&t=PAI%3A%20A%20complete%20private%20computer%20on%20a%20USB%20stick) · [Share on Reddit](https://www.reddit.com/submit?url=https%3A%2F%2Fgithub.com%2Fnirholas%2FPAI&title=PAI%3A%20A%20complete%20private%20computer%20on%20a%20USB%20stick)

## Built for AI agents too

Coding agents and LLM tooling can read this repo directly: [AGENTS.md](./AGENTS.md), [llms.txt](./llms.txt), [llms-full.txt](./llms-full.txt). Point an agent at `https://github.com/nirholas/PAI` and it has the context it needs.

## More from the same author

- [All repositories by nirholas](https://github.com/nirholas/nirholas#readme): the full catalog, grouped by topic
- [three.ws](https://three.ws): the platform for 3D AI agents with Solana wallets, a skill marketplace and x402 payments
- Questions or ideas: [open an issue](https://github.com/nirholas/PAI/issues) or [start a discussion](https://github.com/nirholas/PAI/discussions)

## Contributors

[![Contributors](https://contrib.rocks/image?repo=nirholas/PAI)](https://github.com/nirholas/PAI/graphs/contributors)

<!-- /three.ws:growth -->

<!-- nirholas:watermark -->

---

<!-- /nirholas:watermark -->

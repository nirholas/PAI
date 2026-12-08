# Tools

This document catalogs the **tools** available in the PAI ecosystem — both
the build-time utilities that produce the ISO and the runtime software
that ships on the installed system.

In PAI's context, a **tool** is any build-time or runtime capability an
agent (human or AI) can invoke to accomplish work. The build system
itself is driven by [build.sh](https://github.com/nirholas/pai/blob/main/build.sh) and the live-build hooks in
[config/hooks/live](https://github.com/nirholas/pai/tree/main/config/hooks/live);
see [AGENTS.md](https://github.com/nirholas/pai/blob/main/AGENTS.md) for how those agents operate.

---

## Build-time tools

These tools run on the builder's machine (or inside the build container)
to produce the PAI ISO. They are not present on the shipped system unless
re-installed explicitly.

| Tool | Purpose | Where invoked | Docs |
|------|---------|---------------|------|
| `debootstrap` | Bootstraps a minimal Debian/Ubuntu root filesystem that becomes the base of the live system | `lb bootstrap` stage of [build.sh](https://github.com/nirholas/pai/blob/main/build.sh) | [manpages.debian.org/debootstrap](https://manpages.debian.org/debootstrap) |
| `chroot` | Enters the bootstrapped filesystem so subsequent `apt`, config, and customization steps run in the target environment | Every `*.hook.chroot` script in [config/hooks/live](https://github.com/nirholas/pai/tree/main/config/hooks/live) runs inside it | [manpages.debian.org/chroot](https://manpages.debian.org/chroot) |
| `squashfs-tools` (`mksquashfs`) | Compresses the customized root filesystem into the read-only `filesystem.squashfs` carried on the ISO | `lb binary` stage of [build.sh](https://github.com/nirholas/pai/blob/main/build.sh); installed by [Dockerfile.build](https://github.com/nirholas/pai/blob/main/Dockerfile.build) | [github.com/plougher/squashfs-tools](https://github.com/plougher/squashfs-tools) |
| `xorriso` | Assembles the final hybrid ISO image (UEFI + BIOS bootable) | `lb binary` stage of [build.sh](https://github.com/nirholas/pai/blob/main/build.sh); installed by [Dockerfile.build](https://github.com/nirholas/pai/blob/main/Dockerfile.build) | [gnu.org/software/xorriso](https://www.gnu.org/software/xorriso/) |
| `minisign` | Signs release artifacts so downloaders can verify authenticity | Release workflow, [SECURITY.md](security.md) | [jedisct1.github.io/minisign](https://jedisct1.github.io/minisign/) |
| `sha256sum` | Generates checksums published alongside every ISO | Release workflow | [manpages.debian.org/sha256sum](https://manpages.debian.org/sha256sum) |
| `ShellCheck` | Lints the chroot hooks and helper scripts (see [CONTRIBUTING.md](https://github.com/nirholas/pai/blob/main/CONTRIBUTING.md)) | CI, pre-commit | [shellcheck.net](https://www.shellcheck.net/) |
| Docker build images | Reproducible build environment so any contributor can produce a byte-identical ISO | [Dockerfile.build](https://github.com/nirholas/pai/blob/main/Dockerfile.build) | [Debian bookworm-slim](https://hub.docker.com/_/debian) base with live-build |

---

## Runtime tools

These tools ship on the ISO and are available to end users the moment
they boot. Each group maps to the hook, package list or helper script in
the repository that installs and configures it.

### AI
| Tool | Purpose | Source |
|------|---------|--------|
| `ollama` | Local LLM runtime (CPU-only build). Models run on-device, no cloud calls | [0100-install-ollama.hook.chroot](https://github.com/nirholas/pai/blob/main/config/hooks/live/0100-install-ollama.hook.chroot), [0150-prepull-ollama-models.hook.chroot](https://github.com/nirholas/pai/blob/main/config/hooks/live/0150-prepull-ollama-models.hook.chroot) |
| `pai-models` | PAI utility that detects available RAM and suggests the best Ollama model to download | [pai-models](https://github.com/nirholas/pai/blob/main/config/includes.chroot_after_packages/usr/local/bin/pai-models), [pai-recommend-model](https://github.com/nirholas/pai/blob/main/config/includes.chroot_after_packages/usr/local/bin/pai-recommend-model) |
| Open WebUI | Browser chat interface for the local models | [0200-install-open-webui.hook.chroot](https://github.com/nirholas/pai/blob/main/config/hooks/live/0200-install-open-webui.hook.chroot) |
| `whisper.cpp` | On-device speech-to-text | [0650-install-ai-tools.hook.chroot](https://github.com/nirholas/pai/blob/main/config/hooks/live/0650-install-ai-tools.hook.chroot) |

### Privacy
| Tool | Purpose | Source |
|------|---------|--------|
| `tor` | Routes traffic through the Tor network when Privacy Mode is on | [0550-tor-config.hook.chroot](https://github.com/nirholas/pai/blob/main/config/hooks/live/0550-tor-config.hook.chroot), [pai-privacy](https://github.com/nirholas/pai/blob/main/config/includes.chroot_after_packages/usr/local/bin/pai-privacy) |
| `ufw` | Default-deny host firewall | [0500-firewall.hook.chroot](https://github.com/nirholas/pai/blob/main/config/hooks/live/0500-firewall.hook.chroot) |
| `macchanger` | Randomizes the MAC address | [0450-mac-spoof.hook.chroot](https://github.com/nirholas/pai/blob/main/config/hooks/live/0450-mac-spoof.hook.chroot), [pai-mac-spoof](https://github.com/nirholas/pai/blob/main/config/includes.chroot_after_packages/usr/local/bin/pai-mac-spoof) |
| `mat2` | Strips metadata from documents, images, and media | [0830-configure-encryption-privacy.hook.chroot](https://github.com/nirholas/pai/blob/main/config/hooks/live/0830-configure-encryption-privacy.hook.chroot) |

### Crypto
| Tool | Purpose | Source |
|------|---------|--------|
| `electrum` | Lightweight Bitcoin wallet | [0600-configure-electrum.hook.chroot](https://github.com/nirholas/pai/blob/main/config/hooks/live/0600-configure-electrum.hook.chroot) |
| Feather Wallet | Monero GUI wallet | [0610-install-monero-wallet.hook.chroot](https://github.com/nirholas/pai/blob/main/shared/hooks/live/0610-install-monero-wallet.hook.chroot) |
| `monerod` + `monero-wallet-cli` | Monero node and CLI wallet | [0611-install-monerod.hook.chroot](https://github.com/nirholas/pai/blob/main/shared/hooks/live/0611-install-monerod.hook.chroot) |
| Offline wallet toolkits | Solana, Ethereum and BIP39 wallet generators that run without a network | [0620-install-wallet-toolkits.hook.chroot](https://github.com/nirholas/pai/blob/main/config/hooks/live/0620-install-wallet-toolkits.hook.chroot) |
| Hardware wallet support | Ledger and Trezor device setup | [0810-configure-hw-wallets.hook.chroot](https://github.com/nirholas/pai/blob/main/shared/hooks/live/0810-configure-hw-wallets.hook.chroot) |
| Crypto price ticker | Waybar module showing BTC, ETH and SOL prices | [pai-waybar-crypto](https://github.com/nirholas/pai/blob/main/config/includes.chroot_after_packages/usr/local/bin/pai-waybar-crypto) |

### Dev
| Tool | Purpose | Source |
|------|---------|--------|
| `git`, GitHub CLI, Git LFS, Lazygit | Version control and forge integration | [0730-install-git-tools.hook.chroot](https://github.com/nirholas/pai/blob/main/shared/hooks/live/0730-install-git-tools.hook.chroot) |
| VSCodium | Default graphical editor | [0720-install-vscodium.hook.chroot](https://github.com/nirholas/pai/blob/main/shared/hooks/live/0720-install-vscodium.hook.chroot) |
| Language toolchains | Programming language runtimes and build tools | [0710-install-dev-languages.hook.chroot](https://github.com/nirholas/pai/blob/main/config/hooks/live/0710-install-dev-languages.hook.chroot), [pai-install-devtools](https://github.com/nirholas/pai/blob/main/config/includes.chroot_after_packages/usr/local/bin/pai-install-devtools) |
| Terminal enhancements | Modern shell, prompt (Starship), and CLI utilities | [0740-configure-terminal.hook.chroot](https://github.com/nirholas/pai/blob/main/config/hooks/live/0740-configure-terminal.hook.chroot) |

### Utilities
General user-facing applications: file managers, archivers, media
players, productivity apps, communication clients, and more. The base
package list is [pai-base.list.chroot](https://github.com/nirholas/pai/blob/main/shared/package-lists/pai-base.list.chroot),
and these hooks configure the rest:

- [0840-configure-utilities.hook.chroot](https://github.com/nirholas/pai/blob/main/config/hooks/live/0840-configure-utilities.hook.chroot)
- [0750-configure-media.hook.chroot](https://github.com/nirholas/pai/blob/main/config/hooks/live/0750-configure-media.hook.chroot)
- [0800-configure-networking-privacy.hook.chroot](https://github.com/nirholas/pai/blob/main/config/hooks/live/0800-configure-networking-privacy.hook.chroot)
- [0721-install-signal.hook.chroot](https://github.com/nirholas/pai/blob/main/shared/hooks/live/0721-install-signal.hook.chroot)
- [0722-install-element.hook.chroot](https://github.com/nirholas/pai/blob/main/shared/hooks/live/0722-install-element.hook.chroot)
- [0723-install-joplin.hook.chroot](https://github.com/nirholas/pai/blob/main/shared/hooks/live/0723-install-joplin.hook.chroot)
- [pai-ssh-setup](https://github.com/nirholas/pai/blob/main/config/includes.chroot_after_packages/usr/local/bin/pai-ssh-setup)
- [pai-appstore.desktop](https://github.com/nirholas/pai/blob/main/shared/includes/usr/share/applications/pai-appstore.desktop) (GNOME Software, Flathub)

---

## How to propose a new tool

1. **Open an Issue** describing the tool, why it belongs in PAI, and
   which category it fits (build-time, AI, privacy, crypto, dev, utility).
   Flag any licensing, telemetry, or network-call concerns up front — see
   [ETHICS.md](ETHICS.md) and [PRIVACY.md](PRIVACY.md).
2. **Open a PR** that adds:
   - The matching package in
     [pai-base.list.chroot](https://github.com/nirholas/pai/blob/main/shared/package-lists/pai-base.list.chroot)
     or a new numbered `NNNN-<name>.hook.chroot` script in
     [config/hooks/live](https://github.com/nirholas/pai/tree/main/config/hooks/live).
   - Any helper script under `config/includes.chroot_after_packages/usr/local/bin`.
   - An entry in this file under the appropriate section.
3. Ensure the build still produces a reproducible ISO. See
   [CONTRIBUTING.md](https://github.com/nirholas/pai/blob/main/CONTRIBUTING.md) for the full workflow.

For the agents that review and act on these proposals, see
[AGENTS.md](https://github.com/nirholas/pai/blob/main/AGENTS.md).

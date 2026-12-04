# Changelog

All notable changes to PAI are documented here.

The format is based on [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

> **How to read this** — each released version lists user-visible changes grouped
> by type. If you just want to know whether it's safe to flash a newer ISO, skim
> the `Security` and `Removed` sections and consult [docs/src/MIGRATION.md](MIGRATION.md)
> for the version transition you're making.

Release process is documented in [docs/src/RELEASE.md](RELEASE.md).

## [Unreleased]

### Added

- Raspberry Pi Imager custom repository at `https://pai.direct/imager.json`.
  Users can now add PAI to Imager's OS picker and flash to a Pi SD/USB in three
  clicks — no manual `.img.xz` download required.
- First-boot model picker (`pai-model-picker`, roadmap task 03): detects RAM, suggests a size-matched Ollama model (`llama3.2:1b` / `llama3.2:3b` / `llama3:8b` / `mistral-nemo`), checks connectivity to `registry.ollama.ai` up front, and offers a one-click download with a zenity progress dialog. Skippable, idempotent via `~/.config/pai/.model-picked`, and offline-safe — shows a friendly message and falls back to the baked-in `llama3.2:1b` if there's no internet. Chosen model is written to `~/.config/pai/default-model` for Open WebUI (and future logic) to consume. Invoked from `pai-welcome` on first boot; can be re-run any time.
- **Opt-in encrypted persistence** (`pai-persistence`): first-boot wizard creates a LUKS2 (argon2id) partition on the USB stick that survives reboots. Persists Ollama models (`/var/lib/ollama`), Open WebUI history (`/var/lib/open-webui`), and WiFi credentials (`/etc/NetworkManager/system-connections`), with optional home-directory persistence. Setup is offered automatically at the end of the first-boot wizard and can be re-run any time with `pai-persistence setup`.
- Waybar persistence indicator (`pai-waybar-persistence`): shows a badge when the encrypted persistence partition is active.
- `parted` and `zenity` added to the ARM64 package list (required by `pai-persistence setup`).
- `bash scripts/run-tests.sh` runs every offline test suite (build export,
  flashers, `try.sh`, the `pai` wrapper, documentation links) in one go. No
  root, Docker or network needed.
- `try.sh --iso PATH` boots a local ISO in QEMU, so an image built from
  source can be tried in a VM before any release ISO is published. Nothing is
  downloaded or cached and the file is never deleted. `--sha256` is an
  optional check.

### Changed

- With the firewall active, the port `try.sh` forwards from the host
  (`http://localhost:8080`) only answers after `sudo ufw allow 8080/tcp` is
  run inside the VM. Firefox inside the VM is unaffected. `try.sh` now says
  so when it launches.
- `flash.sh` takes `--arch amd64|arm64` to choose which image to download.
  `arm64/scripts/flash.sh` is now the same script with `arm64` as its
  default, so ARM64 downloads are SHA256-verified too. It previously
  streamed the amd64 `pai.iso` URL straight onto the drive unverified.

### Deprecated

### Removed

### Fixed

- Login MOTD persistence indicator: previously probed `/mnt/persistence` (a path
  nothing ever mounts) and referenced a `.last-save` marker no tool writes, so
  it reported "NOT ACTIVE" even with persistence enabled and suggested a manual
  unlock command that is not needed (live-boot handles LUKS at boot). MOTD now
  uses the same `/run/pai-persistence-active` signal as the waybar indicator
  and reports usage from the bind-mounted `/var/lib/ollama`.
- **Docker builds now deliver the ISO.** `build.sh` and `arm64/build.sh`
  stopped after `lb binary`, so the README command
  `docker run --privileged --rm -v "$PWD/output:/output" pai-builder` finished
  with an empty `output/` and the image was thrown away with the container.
  The builder images now set `PAI_OUTPUT_DIR` (`/output` for amd64,
  `/pai/output` for arm64) and the build copies
  `live-image-<arch>.hybrid.iso` plus a `.sha256` file there. Native builds
  are unchanged: the ISO stays in the build directory. A build that ends
  without an ISO now exits non-zero instead of reporting success.
- **`curl ... | sudo bash` flashing works again.** Piped into bash,
  `flash.sh` read its own source as the answer to "Select drive number" and
  died with `Invalid selection`. Prompts now come from the terminal when the
  script arrives on stdin, and the script stops with a clear message when
  there is no terminal to confirm on.
- `flash.sh` only offers drives whose transport is USB. It used to match
  `usb` anywhere in the `lsblk` line, so an internal disk with "usb" in its
  model name was listed as a flash target. The drive list also shows the
  full model name instead of dropping its first word.
- `flash.sh --local-iso` checks that the file exists (and matches `--sha256`
  when given) before it asks anything, instead of after the drive has been
  confirmed and unmounted.
- `flash.sh` finds the download's checksum in the release `SHA256SUMS`,
  which lists `pai-<version>-<arch>.iso`. It looked for `pai.iso`, a name no
  release uses, so every download would have ended in "Could not determine
  expected SHA256".
- `scripts/flash-usb.sh` flashes the image `build.sh` produces
  (`live-image-<arch>.hybrid.iso` in the build directory or `output/`). It
  only looked for `pai.iso` and told you to run `./build.sh` even right
  after a successful build. An ISO path can be passed as a second argument.
- `try.sh` no longer crashes when QEMU is missing. It sourced
  `/etc/os-release`, whose `VERSION` collided with the script's own readonly
  `VERSION`, so on Debian, Ubuntu and Fedora the run died with
  `VERSION: readonly variable` instead of offering to install QEMU.
- `curl -fsSL https://pai.direct/try | bash` asks "Install QEMU now?" on the
  terminal. Piped into bash it used to read its own source as the answer.
  Without a terminal it prints the install command and stops. The package
  installer is given the terminal as its input too, so it can no longer
  swallow the rest of the piped script and leave you with QEMU installed
  but no VM.
- `try.sh` explains itself when the latest release has no ISO attached.
  Without `jq` installed it exited 1 with no message at all.
- **The website builds again.** `npm run build` in `website/` crashed while
  prerendering `/og/*.png` with `Dynamic require of "fs" is not supported`:
  `@vercel/og` 1.x cannot be imported from Node ESM. The Open Graph images
  are now rendered with `satori` and `@resvg/resvg-wasm` directly, the two
  libraries that package wraps. `npm test` in `website/` covers it.
- `docs/examples.md` no longer starts its build commands with `> `, which
  made a pasted line redirect output into a file named `git` instead of
  running. `docs/getting-started.md` now walks through check, build, try
  and flash instead of ending at `git clone`.
- `pai flash` and `pai try` run on Debian and Ubuntu. The `pai` wrapper
  started the bash flashers with `sh`, which is dash there, so both
  commands died with `set: Illegal option -o pipefail`. `pai flash --help`
  and `pai try --help` now show the options the underlying script accepts.

### Security

- **The firewall now actually starts on the amd64 and arm64 images.** Their
  `0500-firewall` hook ran `ufw --force reset`, which leaves `ENABLED=no` in
  `/etc/ufw/ufw.conf`, and then only enabled the systemd unit. With that
  setting `ufw.service` exits at boot without loading a single rule, so the
  "deny incoming" policy the README promises was never applied and Open WebUI
  (port 8080, no login) was reachable from the local network. The hook now
  writes `ENABLED=yes`, as the `shared/` copy used by the desktop and web
  editions already did.
- **The SSH server is masked on the amd64 and arm64 images.** `openssh-server`
  is in the package list and Debian enables it on install, so sshd was
  listening despite "No SSH server enabled by default". Unmask it yourself
  if you want it: `sudo systemctl unmask --now ssh.service`.
- If you built an ISO from the root `build.sh` or `arm64/build.sh` before
  this change, rebuild it. On a running system, `sudo ufw enable` and
  `sudo systemctl mask --now ssh.service ssh.socket` apply the same fix.

## [0.1.0] — 2026-04-20

First public release of PAI — a bootable USB Linux distribution for private,
offline AI. Flash the ISO to a USB stick, boot any recent amd64 or arm64
machine from it, and you have a self-contained Sway desktop with a local LLM
stack that runs entirely on-device.

### Added

- **Bootable live-USB ISO images** for `amd64` and `arm64`, built from Debian 12.
- **Ollama preinstalled** with the `llama3.2:1b` model baked into the ISO so the
  system works end-to-end with zero network access on first boot.
- **Open WebUI** as the default chat interface, with PAI branding and theming
  applied out of the box.
- **Sway** (Wayland tiling compositor) as the desktop environment.
- **Waybar** status bar with an app launcher and status widgets (network, audio,
  battery, clock).
- **`pai-settings`** — a `wofi`-driven settings menu for quick access to common
  toggles and tools.
- **`pai-shutdown`** — a shutdown helper that wipes memory (zeroing free RAM)
  before powering off, so no residual model/chat state survives in DRAM.
- **UFW firewall** enabled by default with a default-deny inbound policy.
- **MAC address randomization** for WiFi and Ethernet interfaces on every boot.
- **Optional Tor privacy mode** — opt-in toggle that routes system traffic
  through Tor for users who need additional network-level privacy.
- **Documentation site** under [docs/src/]() covering installation,
  USB flashing, privacy posture, known issues, roadmap, and the cloud-builder
  operational runbook.

### Security

- **Ollama pinned to v0.21.0** with SHA256 verification during the ISO build,
  so builds are reproducible and tamper-evident against upstream changes.
- Default-deny inbound firewall (UFW).
- MAC address randomization enabled by default.

### Known limitations

- **No persistence.** Every boot starts from the image; downloaded models and
  chat history are lost on shutdown. An opt-in encrypted persistence layer is
  planned for v0.2 (see [prompts/roadmap/04-persistence-layer.md](prompts/roadmap/04-persistence-layer.md)).
- **No first-boot model picker.** The ISO ships with `llama3.2:1b` regardless
  of host RAM. A hardware-aware picker is planned (see
  [prompts/roadmap/03-model-picker-at-first-boot.md](prompts/roadmap/03-model-picker-at-first-boot.md)).
- **No signed shims for Secure Boot.** Users on Secure Boot machines must
  either disable it or add a MOK manually.
- **Open WebUI authentication is disabled.** PAI is designed as a
  single-user live system where the only person with access is the person
  holding the USB stick. Do not expose the Open WebUI port over a network.

## Links

- [Release runbook](RELEASE.md)
- [Upgrade / migration guide](MIGRATION.md)
- [Project roadmap](prompts/roadmap/)

[Unreleased]: https://github.com/nirholas/pai/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/nirholas/pai/releases/tag/v0.1.0

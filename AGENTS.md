# AGENTS.md

Operating notes for AI coding agents (Claude Code, Codex, Cursor, Copilot and others) working in this repository. Everything here is derived from the files actually in the tree, so trust it over guesses, and update it when the facts change.

## What this repository is

A complete private computer on a USB stick. PAI is a bootable Debian 12 Linux live USB that runs Ollama and Open WebUI locally on x86_64 PCs (and ARM64 machines with the separate ARM64 image): full desktop, local AI, hardened networking, and by default nothing persisted after shutdown. Plug in, boot, work anywhere, pull the stick and nothing stays behind. Your AI on your hardware, no cloud, no accounts. https://pai.direct

- Homepage: https://pai.direct
- Source: https://github.com/nirholas/PAI
- Primary language: Shell
- License: all rights reserved (see the LICENSE file). Some files, including `arm64/LICENSE` and several docs, still say GPL v3; do not add new license claims, and treat `LICENSE` as the authority.

## Repository layout

- `agents/`
- `arm64/`
- `aur-templates/`
- `branding/`
- `bucket-templates/`
- `config/`
- `demo/`
- `desktop/`
- `docs/`
- `scripts/`
- `shared/`
- `skills/`
- `tap-templates/`
- `web/`
- `website/`
- `README.md`
- `LICENSE`
- `CONTRIBUTING.md`
- `SECURITY.md`
- `CHANGELOG.md`
- `CLAUDE.md`

## Setup

The repository root has no package manifest: the ISO is built with Debian live-build inside Docker (`Dockerfile.build` + `build.sh`, see `README.md`). The image is Debian 12 (bookworm), set by `lb config --distribution bookworm`; the build containers themselves use `debian:trixie-slim`. The website under `website/` is a separate Astro project with its own `package.json`.

## Commands

- `bash scripts/run-tests.sh` runs every test suite that needs neither root, Docker nor a network connection. Run it before and after a change. Exit 0 means all passed, 1 means a suite failed, 2 means a suite could not run because a tool (`fakeroot`, `node`, `script`, `setsid`) is missing.
- Individual suites: `scripts/build.sh.tests.sh` (ISO export, file modes, firewall hook), `scripts/flash.sh.tests.sh`, `scripts/flash-usb.sh.tests.sh`, `scripts/try.sh.tests.sh`, `scripts/pai.tests.sh`, `scripts/test-doc-links.mjs` (README links, hook table, project tree), `scripts/test-imager-manifest.mjs`.
- `scripts/flash.sh.tests.sh` and `scripts/flash-usb.sh.tests.sh` need root or `fakeroot`; without either, `run-tests.sh` reports them as not run. Run them directly with `sudo bash scripts/flash.sh.tests.sh` (they only call stand-in `dd`, `umount` and `lsblk`).
- The suites replace `lb`, `lsblk`, `dd`, `curl`, `sudo` and QEMU with stand-ins on `PATH`. They never build an image, write to a device or install anything.
- Build the ISO: `docker build -f Dockerfile.build -t pai-builder .` then `docker run --privileged --rm -v "$PWD/output:/output" pai-builder`. It needs about 32 GB of disk and downloads several GB.
- Website: `cd website && npm ci && npm test && npm run build`. `npm test` renders an Open Graph image, the step that breaks the whole build when the image renderer cannot load.
- `scripts/flash.ps1.tests.ps1` and `scripts/try.ps1.tests.ps1` are Pester v5 suites for the Windows scripts and need PowerShell.

## Things that must stay in sync

- `config/` (amd64) and `arm64/config/` are parallel trees, and `shared/` feeds the `desktop/` and `web/` editions. A fix to a hook in one tree usually belongs in the others. `scripts/build.sh.tests.sh` enforces this for the firewall hook.
- `scripts/flash.sh` and `arm64/scripts/flash.sh` may differ only in the `ARCH=` default. `scripts/flash-usb.sh` and `arm64/scripts/flash-usb.sh` are identical.
- The README "Hook Reference" table and "Project Structure" tree are checked against the tree by `scripts/test-doc-links.mjs`.

## Conventions

- Read `CONTRIBUTING.md` before opening a pull request.
- User-visible changes get an entry in `CHANGELOG.md`.
- `CLAUDE.md` holds additional, more detailed operating rules; it takes precedence where the two overlap.
- Read the surrounding code before adding to it, and match its naming, file organisation and error-handling style.
- Keep `README.md` accurate: if a change alters behaviour, commands or configuration, update the docs in the same commit.
- Do not leave TODO comments, stub functions, placeholder data or commented-out code behind. Finish what you start or leave it out.
- Small, focused commits with a subject line that describes the change, not the act of committing.

## Where to raise things

- Bugs and feature requests: https://github.com/nirholas/PAI/issues
- Questions and ideas: https://github.com/nirholas/PAI/discussions
- Security issues: follow `SECURITY.md`, never a public issue.

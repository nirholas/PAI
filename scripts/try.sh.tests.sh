#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Tests for scripts/try.sh: argument handling, release lookup, download and
# SHA256 verification, the ISO cache, booting a local ISO, and the QEMU
# install prompt under `curl ... | bash`.
# Run: bash scripts/try.sh.tests.sh
#
# try.sh downloads a multi-GB image, may install packages and opens a VM. The
# tests run it with a PATH that holds only a small toolbox of real utilities
# plus stand-ins for curl (network), sudo (package install) and
# qemu-system-x86_64 (the VM), and with HOME and the cache redirected into a
# temp directory. Nothing is downloaded, installed or booted.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TRY_SH="$SCRIPT_DIR/try.sh"

for tool in script setsid sha256sum; do
    command -v "$tool" >/dev/null 2>&1 || { echo "try.sh.tests.sh needs '$tool'." >&2; exit 2; }
done

case "$(uname -s)-$(uname -m)" in
    Linux-x86_64|Linux-amd64) ;;
    *)
        echo "try.sh.tests.sh exercises the Linux amd64 path of try.sh and cannot run on $(uname -s) $(uname -m)." >&2
        exit 2
        ;;
esac

PASS=0
FAIL=0
TOTAL=0

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
OUT="$WORK/out"
export FAKE_LOG="$WORK/calls.log"
export FAKE_RELEASE_JSON="$WORK/release.json"
export FAKE_SUMS="$WORK/SHA256SUMS"
export FAKE_ISO="$WORK/served.iso"
export FAKE_BIN="$WORK/bin"
export QEMU_STUB="$WORK/qemu-stub"
SANDBOX_HOME="$WORK/home"
CACHE="$WORK/cache"
CACHED_ISO_DIR="$CACHE/pai"

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); TOTAL=$((TOTAL + 1)); }
fail() {
    echo "  FAIL: $1"
    echo "        exit: $RC"
    echo "        output: $(tr -d '\r' < "$OUT" | tail -n 3 | tr '\n' '|')"
    echo "        calls: $(tr '\n' '|' < "$FAKE_LOG")"
    FAIL=$((FAIL + 1)); TOTAL=$((TOTAL + 1))
}
check() { # check <description> <command...>
    local description="$1"
    shift
    if "$@"; then pass "$description"; else fail "$description"; fi
}
skip() { echo "  SKIP: $1"; }

out_has() { tr -d '\r' < "$OUT" | grep -qE -- "$1"; }
out_lacks() { ! out_has "$1"; }
called() { grep -qE -- "$1" "$FAKE_LOG"; }
not_called() { ! called "$1"; }
exit_is() { [[ "$RC" -eq "$1" ]]; }

# ─── Toolbox: the real utilities try.sh may use, and nothing else ─────────────
# A PATH built from these keeps a QEMU or jq installed on the test machine
# from changing which branch of try.sh runs.
TOOLBOX="$WORK/toolbox"
mkdir -p "$TOOLBOX" "$FAKE_BIN" "$SANDBOX_HOME"
for tool in bash cat awk grep sed basename dirname mkdir rm rmdir nproc uname head cut sleep sha256sum tr cp; do
    ln -s "$(command -v "$tool")" "$TOOLBOX/$tool"
done
JQ_BOX="$WORK/jqbox"
mkdir -p "$JQ_BOX"
if command -v jq >/dev/null 2>&1; then
    ln -s "$(command -v jq)" "$JQ_BOX/jq"
fi

# ─── Stand-ins ────────────────────────────────────────────────────────────────
cat > "$FAKE_BIN/curl" <<'EOF'
#!/usr/bin/env bash
out=""
url=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        -o) out="$2"; shift 2 ;;
        http*) url="$1"; shift ;;
        *) shift ;;
    esac
done
echo "curl $url" >> "$FAKE_LOG"
case "$url" in
    *api.github.com*) cat "$FAKE_RELEASE_JSON" ;;
    *SHA256SUMS) cat "$FAKE_SUMS" ;;
    *unreachable*) exit 6 ;;
    *.iso) cp "$FAKE_ISO" "$out" ;;
    *) exit 22 ;;
esac
EOF

cat > "$QEMU_STUB" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "--version" ]]; then
    echo "QEMU emulator version 8.2.0"
    exit 0
fi
echo "qemu $*" >> "$FAKE_LOG"
EOF

# "Installing" QEMU means the binary shows up on PATH afterwards. Package
# managers and the maintainer scripts they run may read stdin, so the stand-in
# drains it whenever it is not a terminal. Under `curl ... | bash` that stdin
# would be the rest of try.sh unless try.sh points the installer elsewhere.
cat > "$FAKE_BIN/sudo" <<'EOF'
#!/usr/bin/env bash
echo "sudo $*" >> "$FAKE_LOG"
if [[ ! -t 0 ]]; then
    cat > /dev/null
fi
cp "$QEMU_STUB" "$FAKE_BIN/qemu-system-x86_64"
EOF
chmod +x "$FAKE_BIN/curl" "$FAKE_BIN/sudo" "$QEMU_STUB"

qemu_installed() { cp "$QEMU_STUB" "$FAKE_BIN/qemu-system-x86_64"; }
qemu_missing() { rm -f "$FAKE_BIN/qemu-system-x86_64"; }
reset() { : > "$FAKE_LOG"; : > "$OUT"; rm -rf "$CACHE"; qemu_installed; RC=0; }

SANDBOX_PATH="$FAKE_BIN:$TOOLBOX"

# run [args...]: try.sh run from a file, no input.
run() {
    set +e
    env -i HOME="$SANDBOX_HOME" XDG_CACHE_HOME="$CACHE" PATH="$SANDBOX_PATH" \
        FAKE_LOG="$FAKE_LOG" FAKE_RELEASE_JSON="$FAKE_RELEASE_JSON" FAKE_SUMS="$FAKE_SUMS" \
        FAKE_ISO="$FAKE_ISO" FAKE_BIN="$FAKE_BIN" QEMU_STUB="$QEMU_STUB" \
        bash "$TRY_SH" "$@" > "$OUT" 2>&1 < /dev/null
    RC=$?
    set -e
}

# run_piped_tty <answers> [args...]: the documented `curl ... | bash` shape.
# The script arrives on stdin and the answers are typed on a terminal, which
# `script` provides as a pty.
run_piped_tty() {
    local answers="$1"
    shift
    local cmd arg
    printf -v cmd 'cat %q | bash -s --' "$TRY_SH"
    for arg in "$@"; do printf -v cmd '%s %q' "$cmd" "$arg"; done
    set +e
    { sleep 1; printf '%b' "$answers"; sleep 1; } | env -i HOME="$SANDBOX_HOME" XDG_CACHE_HOME="$CACHE" \
        PATH="$SANDBOX_PATH" FAKE_LOG="$FAKE_LOG" FAKE_RELEASE_JSON="$FAKE_RELEASE_JSON" \
        FAKE_SUMS="$FAKE_SUMS" FAKE_ISO="$FAKE_ISO" FAKE_BIN="$FAKE_BIN" QEMU_STUB="$QEMU_STUB" \
        "$(command -v script)" -qec "$cmd" /dev/null > "$OUT" 2>&1
    RC=$?
    set -e
}

# run_piped_no_tty [args...]: script on stdin, no terminal at all.
run_piped_no_tty() {
    set +e
    env -i HOME="$SANDBOX_HOME" XDG_CACHE_HOME="$CACHE" PATH="$SANDBOX_PATH" \
        FAKE_LOG="$FAKE_LOG" FAKE_RELEASE_JSON="$FAKE_RELEASE_JSON" FAKE_SUMS="$FAKE_SUMS" \
        FAKE_ISO="$FAKE_ISO" FAKE_BIN="$FAKE_BIN" QEMU_STUB="$QEMU_STUB" \
        "$(command -v setsid)" -w bash -s -- "$@" < "$TRY_SH" > "$OUT" 2>&1
    RC=$?
    set -e
}

echo "published image" > "$FAKE_ISO"
ISO_SHA="$(sha256sum "$FAKE_ISO" | awk '{print $1}')"
WRONG_SHA="0000000000000000000000000000000000000000000000000000000000000000"
ISO_URL="https://example.invalid/pai-0.1.0-amd64.iso"
LOCAL_ISO="$WORK/live-image-amd64.hybrid.iso"
echo "locally built image" > "$LOCAL_ISO"

release_with_iso() {
    cat > "$FAKE_RELEASE_JSON" <<'JSON'
{
  "assets": [
    {
      "name": "pai-0.1.0-arm64.iso",
      "browser_download_url": "https://github.com/nirholas/pai/releases/download/v0.1.0/pai-0.1.0-arm64.iso"
    },
    {
      "name": "pai-0.1.0-amd64.iso",
      "browser_download_url": "https://github.com/nirholas/pai/releases/download/v0.1.0/pai-0.1.0-amd64.iso"
    },
    {
      "name": "SHA256SUMS",
      "browser_download_url": "https://github.com/nirholas/pai/releases/download/v0.1.0/SHA256SUMS"
    }
  ]
}
JSON
    printf '%s\n' "$WRONG_SHA  pai-0.1.0-arm64.iso" "$ISO_SHA  pai-0.1.0-amd64.iso" > "$FAKE_SUMS"
}

# The state of the v0.1.0 release: checksums attached, no ISO.
release_without_iso() {
    cat > "$FAKE_RELEASE_JSON" <<'JSON'
{
  "assets": [
    {
      "name": "SHA256SUMS",
      "browser_download_url": "https://github.com/nirholas/pai/releases/download/v0.1.0/SHA256SUMS"
    }
  ]
}
JSON
    printf '%s\n' "$ISO_SHA  pai-0.1.0-amd64.iso" > "$FAKE_SUMS"
}

# ─── Help and version ─────────────────────────────────────────────────────────
echo "=== Help and version ==="

reset; run --help
check "--help exits 0" exit_is 0
check "--help shows usage" out_has "Usage:"
for flag in --iso --iso-url --sha256 --ram --cpus --port --keep --no-kvm --headless --force-low-ram; do
    check "--help documents $flag" out_has "^  $flag( |$)"
done
check "--help shows examples" out_has "Examples:"
check "--help makes no network call" not_called "^curl"

reset; run --version
check "--version exits 0" exit_is 0
check "--version shows version" out_has "^try.sh [0-9]+\.[0-9]+\.[0-9]+$"

# ─── Parameter validation ─────────────────────────────────────────────────────
echo ""
echo "=== Parameter validation ==="

reset; run --iso-url "$ISO_URL"
check "--iso-url without --sha256 exits 1" exit_is 1
check "--iso-url without --sha256 says the hash is required" out_has "sha256.*required"

reset; run --ram 1024
check "--ram below minimum exits 1" exit_is 1
check "--ram below minimum explains the limit" out_has "4 GiB minimum"

reset; run --ram 1024 --force-low-ram --no-kvm --iso "$LOCAL_ISO"
check "--force-low-ram lifts the minimum" out_lacks "4 GiB minimum"
check "--force-low-ram boots with the requested memory" called "^qemu .*-m 1024M"

reset; run --ram notanumber
check "non-numeric --ram exits 1" exit_is 1

reset; run --port 99999
check "out-of-range --port exits 1" exit_is 1

reset; run --bogus-flag
check "unknown flag exits 1" exit_is 1
check "unknown flag is named" out_has "Unknown option: --bogus-flag"

for flag in --iso --iso-url --sha256 --ram --cpus --port; do
    reset; run "$flag"
    check "$flag without a value exits 1 and says so" bash -c "[[ $RC -eq 1 ]] && tr -d '\r' < '$OUT' | grep -q -- '$flag requires a value'"
done

reset; run --iso "$LOCAL_ISO" --iso-url "$ISO_URL" --sha256 "$ISO_SHA"
check "--iso together with --iso-url is rejected" bash -c "[[ $RC -eq 1 ]] && grep -q 'either --iso or --iso-url' '$OUT'"

check "validation errors make no network call" not_called "^curl"

# ─── Download and verification ────────────────────────────────────────────────
echo ""
echo "=== Download and verification ==="

reset; run --iso-url "$ISO_URL" --sha256 "$ISO_SHA" --no-kvm --keep
check "matching hash: exits 0" exit_is 0
check "matching hash: reports it verified" out_has "SHA256 verified"
check "matching hash: boots the downloaded ISO" called "^qemu .*-cdrom $CACHED_ISO_DIR/pai-0.1.0-amd64.iso"
check "forwards the default port to the chat UI" called "^qemu .*hostfwd=tcp::8080-:8080"
check "says the VM firewall has to allow the forwarded port" out_has "sudo ufw allow 8080/tcp"
check "names the host URL the forward answers on" out_has "http://localhost:8080"
check "--keep leaves the ISO in the cache" test -f "$CACHED_ISO_DIR/pai-0.1.0-amd64.iso"

# Same cache, so the second run must not download again.
: > "$FAKE_LOG"
run --iso-url "$ISO_URL" --sha256 "$ISO_SHA" --no-kvm --port 9090
check "cached ISO with the right hash is reused" out_has "Cache hit"
check "cache hit downloads nothing" not_called "^curl"
check "--port changes the forwarded host port" called "^qemu .*hostfwd=tcp::9090-:8080"
check "without --keep the cached ISO is removed on exit" test ! -e "$CACHED_ISO_DIR/pai-0.1.0-amd64.iso"

reset; run --iso-url "$ISO_URL" --sha256 "$WRONG_SHA" --no-kvm
check "hash mismatch exits 2" exit_is 2
check "hash mismatch is reported" out_has "SHA256 mismatch"
check "hash mismatch never boots the image" not_called "^qemu"
check "hash mismatch deletes the bad download" test ! -e "$CACHED_ISO_DIR/pai-0.1.0-amd64.iso"

reset
mkdir -p "$CACHED_ISO_DIR"
echo "stale partial download" > "$CACHED_ISO_DIR/pai-0.1.0-amd64.iso"
run --iso-url "$ISO_URL" --sha256 "$ISO_SHA" --no-kvm
check "cached ISO with the wrong hash is downloaded again" called "^curl $ISO_URL"
check "and the fresh download is booted" called "^qemu "

reset; run --iso-url "https://unreachable.invalid/pai.iso" --sha256 "$ISO_SHA" --no-kvm
check "failed download exits 2" exit_is 2
check "failed download never boots" not_called "^qemu"

# ─── Release lookup ───────────────────────────────────────────────────────────
echo ""
echo "=== Release lookup ==="

release_with_iso
reset; run --no-kvm
check "without jq: picks the amd64 ISO from the latest release" called "^curl https://github.com/nirholas/pai/releases/download/v0.1.0/pai-0.1.0-amd64.iso"
check "without jq: takes that ISO's hash from SHA256SUMS" out_has "SHA256: $ISO_SHA"
check "without jq: boots it" called "^qemu "

if [[ -e "$JQ_BOX/jq" ]]; then
    SANDBOX_PATH="$FAKE_BIN:$TOOLBOX:$JQ_BOX"
    reset; run --no-kvm
    check "with jq: picks the amd64 ISO from the latest release" called "^curl https://github.com/nirholas/pai/releases/download/v0.1.0/pai-0.1.0-amd64.iso"
    check "with jq: takes that ISO's hash from SHA256SUMS" out_has "SHA256: $ISO_SHA"
    SANDBOX_PATH="$FAKE_BIN:$TOOLBOX"
else
    skip "jq is not installed, so the jq parsing path was not exercised"
fi

release_without_iso
reset; run --no-kvm
check "release without an ISO exits 2" exit_is 2
check "release without an ISO says so" out_has "No ISO asset found in the latest release"
check "release without an ISO points at building from source" out_has "Dockerfile.build"
check "release without an ISO shows how to boot the built image" out_has "try.sh --iso output/live-image-amd64.hybrid.iso"
check "release without an ISO never boots" not_called "^qemu"

# ─── Local ISO ────────────────────────────────────────────────────────────────
echo ""
echo "=== --iso (local image) ==="

reset; run --iso "$LOCAL_ISO" --no-kvm
check "exits 0" exit_is 0
check "boots the given file" called "^qemu .*-cdrom $LOCAL_ISO"
check "makes no network call" not_called "^curl"
check "leaves the user's ISO in place" test -f "$LOCAL_ISO"
check "creates no cache directory" test ! -e "$CACHED_ISO_DIR"

reset; run --iso "$LOCAL_ISO" --sha256 "$WRONG_SHA" --no-kvm
check "--sha256 that does not match the local ISO exits 2" exit_is 2
check "and never boots it" not_called "^qemu"
check "and does not delete the user's file" test -f "$LOCAL_ISO"

reset; run --iso "$WORK/missing.iso" --no-kvm
check "a missing local ISO exits 1" exit_is 1
check "a missing local ISO is named" out_has "ISO not found: $WORK/missing.iso"

# ─── QEMU install prompt ──────────────────────────────────────────────────────
echo ""
echo "=== QEMU install prompt ==="

DISTRO_ID="$(. /etc/os-release 2>/dev/null && echo "${ID:-unknown}")"
case "$DISTRO_ID" in
    debian|ubuntu|linuxmint|pop|fedora|rhel|centos|rocky|alma|arch|manjaro|endeavouros|opensuse*|sles)
        reset; qemu_missing
        run_piped_tty 'y\n' --iso "$LOCAL_ISO" --no-kvm
        check "piped into bash, 'y' typed on the terminal: runs the install command" called "^sudo .*qemu"
        check "piped into bash, 'y' typed on the terminal: then boots the VM" called "^qemu .*-cdrom $LOCAL_ISO"
        check "piped into bash, 'y' typed on the terminal: exits 0" exit_is 0

        reset; qemu_missing
        run_piped_tty 'n\n' --iso "$LOCAL_ISO" --no-kvm
        check "piped into bash, 'n' typed on the terminal: installs nothing" not_called "^sudo"
        check "piped into bash, 'n' typed on the terminal: exits 4" exit_is 4

        reset; qemu_missing
        run_piped_no_tty --iso "$LOCAL_ISO" --no-kvm
        check "piped into bash without a terminal: installs nothing" not_called "^sudo"
        check "piped into bash without a terminal: prints the install command to run" out_has "sudo .*qemu"
        check "piped into bash without a terminal: exits 3" exit_is 3
        ;;
    *)
        skip "try.sh cannot install QEMU on '$DISTRO_ID', so the install prompt was not exercised"
        ;;
esac

# ─── Summary ──────────────────────────────────────────────────────────────────
echo ""
echo "════════════════════════════════"
echo "Results: $PASS passed, $FAIL failed, $TOTAL total"
echo "════════════════════════════════"

if [[ "$FAIL" -gt 0 ]]; then
    exit 1
fi
exit 0

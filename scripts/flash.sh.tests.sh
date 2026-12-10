#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Tests for scripts/flash.sh and its arm64 twin: prompts under `curl | sudo bash`,
# drive detection, --local-iso handling and SHA256 lookup for downloads.
# Run: bash scripts/flash.sh.tests.sh
#
# flash.sh insists on root and writes to block devices. The tests run it under
# fakeroot (unless already root) and put stand-ins for lsblk, umount, dd, sync
# and curl first on PATH, so no real device is listed or written.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
FLASH_SH="$SCRIPT_DIR/flash.sh"
FLASH_SH_ARM64="$REPO_ROOT/arm64/scripts/flash.sh"

if [[ $EUID -eq 0 ]]; then
    AS_ROOT=()
elif command -v fakeroot >/dev/null 2>&1; then
    AS_ROOT=(fakeroot)
else
    echo "flash.sh.tests.sh needs root or fakeroot (apt-get install fakeroot)." >&2
    exit 2
fi
for tool in script setsid; do
    command -v "$tool" >/dev/null 2>&1 || { echo "flash.sh.tests.sh needs '$tool' (util-linux)." >&2; exit 2; }
done

PASS=0
FAIL=0
TOTAL=0

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); TOTAL=$((TOTAL + 1)); }
fail() {
    echo "  FAIL: $1"
    echo "        output: $(tr -d '\r' < "$OUT" | tail -n 4 | tr '\n' '|')"
    echo "        device calls: $(tr '\n' '|' < "$FAKE_LOG")"
    FAIL=$((FAIL + 1)); TOTAL=$((TOTAL + 1))
}
check() { # check <description> <command...>
    local description="$1"
    shift
    if "$@"; then pass "$description"; else fail "$description"; fi
}

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
OUT="$WORK/out"
export FAKE_LOG="$WORK/device-calls.log"
export FAKE_LSBLK="$WORK/lsblk.txt"
export FAKE_SUMS="$WORK/SHA256SUMS"
export FAKE_ISO="$WORK/served.iso"

# ─── Stand-ins for device and network tools ───────────────────────────────────
FAKE_BIN="$WORK/bin"
mkdir -p "$FAKE_BIN"

cat > "$FAKE_BIN/lsblk" <<'EOF'
#!/usr/bin/env bash
cat "$FAKE_LSBLK"
EOF

for tool in umount dd; do
    cat > "$FAKE_BIN/$tool" <<EOF
#!/usr/bin/env bash
echo "$tool \$*" >> "\$FAKE_LOG"
EOF
done

cat > "$FAKE_BIN/sync" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF

# Serves a release the way GitHub and the ISO mirror do: release JSON that
# points at a SHA256SUMS asset, the sums file itself, and the ISO body.
cat > "$FAKE_BIN/curl" <<'EOF'
#!/usr/bin/env bash
out=""
url=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        -o) out="$2"; shift 2 ;;
        -r|--max-time) shift 2 ;;
        http*) url="$1"; shift ;;
        *) shift ;;
    esac
done
case "$url" in
    *api.github.com*)
        if [[ "${FAKE_RELEASE_MODE:-}" == "per-arch" ]]; then
            echo '{"assets":[{"name":"pai-0.1.0-amd64.iso.sha256","browser_download_url":"https://github.com/nirholas/pai/releases/download/v0.1.0/pai-0.1.0-amd64.iso.sha256"},{"name":"pai-0.1.0-arm64.iso.sha256","browser_download_url":"https://github.com/nirholas/pai/releases/download/v0.1.0/pai-0.1.0-arm64.iso.sha256"}]}'
        else
            echo '{"assets":[{"name":"SHA256SUMS","browser_download_url":"https://github.com/nirholas/pai/releases/download/v0.1.0/SHA256SUMS"}]}'
        fi
        ;;
    *SHA256SUMS)
        cat "$FAKE_SUMS"
        ;;
    *amd64.iso.sha256)
        grep 'amd64' "$FAKE_SUMS"
        ;;
    *arm64.iso.sha256)
        grep 'arm64' "$FAKE_SUMS"
        ;;
    *.iso)
        echo "$url" >> "$FAKE_LOG.urls"
        if [[ -n "$out" && "$out" != /dev/null ]]; then cp "$FAKE_ISO" "$out"; fi
        ;;
    *) exit 22 ;;
esac
EOF
chmod +x "$FAKE_BIN"/*

usb_only() { echo "sdz 14.9G usb SanDisk Ultra Fit" > "$FAKE_LSBLK"; }
reset() { : > "$FAKE_LOG"; : > "$FAKE_LOG.urls"; : > "$OUT"; usb_only; }

LOCAL_ISO="$WORK/live-image-amd64.hybrid.iso"
echo "locally built image" > "$LOCAL_ISO"
echo "published image" > "$FAKE_ISO"
ISO_SHA="$(sha256sum "$FAKE_ISO" | awk '{print $1}')"

# run_file <script> <answers> [args...]: script run from a file, answers on stdin.
run_file() {
    local script="$1" answers="$2"
    shift 2
    set +e
    printf '%b' "$answers" | PATH="$FAKE_BIN:$PATH" "${AS_ROOT[@]}" bash "$script" "$@" > "$OUT" 2>&1
    RC=$?
    set -e
}

# run_piped_tty <script> <answers> [args...]: the documented
# `curl ... | sudo bash` shape. The script arrives on stdin and the answers are
# typed on a terminal, which `script` provides as a pty.
run_piped_tty() {
    local script="$1" answers="$2"
    shift 2
    local cmd
    printf -v cmd 'cat %q | PATH=%q %s bash -s --' "$script" "$FAKE_BIN:$PATH" "${AS_ROOT[*]}"
    local arg
    for arg in "$@"; do printf -v cmd '%s %q' "$cmd" "$arg"; done
    set +e
    { sleep 1; printf '%b' "$answers"; sleep 1; } | script -qec "$cmd" /dev/null > "$OUT" 2>&1
    RC=$?
    set -e
}

# run_piped_no_tty <script> [args...]: script on stdin, no terminal at all
# (cron, CI, `ssh host 'curl ... | sudo bash'`).
run_piped_no_tty() {
    local script="$1"
    shift
    set +e
    PATH="$FAKE_BIN:$PATH" setsid -w "${AS_ROOT[@]}" bash -s -- "$@" < "$script" > "$OUT" 2>&1
    RC=$?
    set -e
}

flashed() { grep -q "^dd if=$1 of=$2 " "$FAKE_LOG"; }
no_device_touched() { [[ ! -s "$FAKE_LOG" ]]; }
out_has() { tr -d '\r' < "$OUT" | grep -qE -- "$1"; }
out_lacks() { ! out_has "$1"; }

# ─── Prompts ──────────────────────────────────────────────────────────────────
echo "=== Prompts ==="

reset
run_file "$FLASH_SH" '1\nYES\n' --local-iso "$LOCAL_ISO"
check "run from a file, answers on stdin: flashes the chosen drive" flashed "$LOCAL_ISO" /dev/sdz

reset
run_piped_tty "$FLASH_SH" '1\nYES\n' --local-iso "$LOCAL_ISO"
check "piped into bash, answers typed on the terminal: flashes the chosen drive" flashed "$LOCAL_ISO" /dev/sdz

reset
run_piped_no_tty "$FLASH_SH" --local-iso "$LOCAL_ISO"
check "piped into bash without a terminal: exits non-zero" test "$RC" -ne 0
check "piped into bash without a terminal: says a terminal is needed" out_has "terminal"
check "piped into bash without a terminal: touches no device" no_device_touched

reset
run_file "$FLASH_SH" '1\nno\n' --local-iso "$LOCAL_ISO"
check "anything but YES aborts without touching a device" no_device_touched

reset
run_file "$FLASH_SH" '7\n' --local-iso "$LOCAL_ISO"
check "an out-of-range drive number is rejected" out_has "Invalid selection: 7"
check "an out-of-range drive number touches no device" no_device_touched

# ─── Drive detection ──────────────────────────────────────────────────────────
echo ""
echo "=== Drive detection ==="

reset
run_file "$FLASH_SH" '1\nno\n' --local-iso "$LOCAL_ISO"
check "the drive list shows the whole model name" out_has "sdz +14.9G +SanDisk Ultra Fit"

reset
printf '%s\n' "sda 1.8T sata Backup usb-archive" "sdz 14.9G usb SanDisk Ultra Fit" > "$FAKE_LSBLK"
run_file "$FLASH_SH" '1\nYES\n' --local-iso "$LOCAL_ISO"
check "a SATA disk whose model mentions usb is not offered" out_lacks "sda"
check "with that disk present, choice 1 is still the USB drive" flashed "$LOCAL_ISO" /dev/sdz

reset
echo "sda 1.8T sata Internal" > "$FAKE_LSBLK"
run_file "$FLASH_SH" '' --local-iso "$LOCAL_ISO"
check "no USB drive: explains and exits non-zero" out_has "No USB drives found"

# ─── --local-iso ──────────────────────────────────────────────────────────────
echo ""
echo "=== --local-iso ==="

reset
run_file "$FLASH_SH" '1\nYES\n' --local-iso "$WORK/does-not-exist.iso"
check "a missing ISO exits non-zero" test "$RC" -ne 0
check "a missing ISO is named in the error" out_has "Local ISO not found: $WORK/does-not-exist.iso"
check "a missing ISO is reported before any drive is unmounted" no_device_touched
check "a missing ISO is reported before the erase confirmation" out_lacks "ALL DATA ON THIS DEVICE"

reset
run_file "$FLASH_SH" '' --local-iso
check "--local-iso without a path exits non-zero" test "$RC" -ne 0
check "--local-iso without a path says a value is required" out_has "--local-iso requires a value"

reset
run_file "$FLASH_SH" '1\nYES\n' --local-iso "$LOCAL_ISO" --sha256 "$ISO_SHA"
check "--sha256 that does not match the local ISO refuses to flash" no_device_touched

# ─── Download and verification ────────────────────────────────────────────────
echo ""
echo "=== Download and verification ==="

reset
printf '%s\n' \
    "$ISO_SHA  pai-0.1.0-amd64.iso" \
    "0000000000000000000000000000000000000000000000000000000000000000  pai-0.1.0-arm64.iso" > "$FAKE_SUMS"
run_file "$FLASH_SH" '1\nYES\n'
check "amd64: hash is found under the release name pai-<version>-amd64.iso" out_has "SHA256 OK: $ISO_SHA"
check "amd64: the verified download is flashed" grep -q "^dd if=.* of=/dev/sdz " "$FAKE_LOG"
check "amd64: downloads the amd64 image" grep -q "pai-amd64.iso" "$FAKE_LOG.urls"

reset
printf '%s\n' \
    "0000000000000000000000000000000000000000000000000000000000000000  pai-0.1.0-amd64.iso" \
    "$ISO_SHA  pai-0.1.0-arm64.iso" > "$FAKE_SUMS"
run_file "$FLASH_SH" '1\nYES\n'
check "amd64: a download that does not match its hash is never flashed" bash -c "! grep -q '^dd ' '$FAKE_LOG'"
check "amd64: the mismatch is reported" out_has "SHA256 mismatch"

# The published v0.1.0 release has no SHA256SUMS asset, only one
# pai-<version>-<arch>.iso.sha256 file per image. The flasher must use those.
reset
printf '%s\n' \
    "$ISO_SHA  pai-amd64.iso" \
    "0000000000000000000000000000000000000000000000000000000000000000  pai-arm64.iso" > "$FAKE_SUMS"
FAKE_RELEASE_MODE=per-arch run_file "$FLASH_SH" '1\nYES\n'
check "amd64: a release with only per-image .sha256 assets is verified" out_has "SHA256 OK: $ISO_SHA"
check "amd64: the image verified from a per-image .sha256 asset is flashed" grep -q "^dd if=.* of=/dev/sdz " "$FAKE_LOG"

reset
printf '%s\n' \
    "0000000000000000000000000000000000000000000000000000000000000000  pai-amd64.iso" \
    "$ISO_SHA  pai-arm64.iso" > "$FAKE_SUMS"
FAKE_RELEASE_MODE=per-arch run_file "$FLASH_SH" '1\nYES\n'
check "amd64: a mismatch against a per-image .sha256 asset is never flashed" bash -c "! grep -q '^dd ' '$FAKE_LOG'"
check "amd64: a mismatch against a per-image .sha256 asset is reported" out_has "SHA256 mismatch"

reset
printf '%s\n' \
    "0000000000000000000000000000000000000000000000000000000000000000  pai-amd64.iso" \
    "$ISO_SHA  pai-arm64.iso" > "$FAKE_SUMS"
FAKE_RELEASE_MODE=per-arch run_file "$FLASH_SH" '1\nYES\n' --arch arm64
check "arm64: the arm64 .sha256 asset is the one used" out_has "SHA256 OK: $ISO_SHA"

reset
printf '%s\n' \
    "0000000000000000000000000000000000000000000000000000000000000000  pai-0.1.0-amd64.iso" \
    "$ISO_SHA  pai-0.1.0-arm64.iso" > "$FAKE_SUMS"
run_file "$FLASH_SH" '1\nYES\n' --arch arm64
check "--arch arm64 downloads the arm64 image" grep -q "pai-arm64.iso" "$FAKE_LOG.urls"
check "--arch arm64 verifies against the arm64 hash" out_has "SHA256 OK: $ISO_SHA"

reset
run_file "$FLASH_SH" '' --arch riscv64
check "an unknown --arch is rejected" out_has "Unsupported architecture: riscv64"

# ─── arm64 twin ───────────────────────────────────────────────────────────────
echo ""
echo "=== arm64/scripts/flash.sh ==="

reset
run_file "$FLASH_SH_ARM64" '1\nYES\n'
check "defaults to the arm64 image" grep -q "pai-arm64.iso" "$FAKE_LOG.urls"
check "verifies the download before flashing" out_has "SHA256 OK: $ISO_SHA"

reset
run_piped_tty "$FLASH_SH_ARM64" '1\nYES\n' --local-iso "$LOCAL_ISO"
check "piped into bash, answers typed on the terminal: flashes the chosen drive" flashed "$LOCAL_ISO" /dev/sdz

reset
if diff <(grep -v '^ARCH=' "$FLASH_SH") <(grep -v '^ARCH=' "$FLASH_SH_ARM64") > "$OUT" 2>&1; then
    pass "differs from scripts/flash.sh only in the default architecture"
else
    fail "differs from scripts/flash.sh only in the default architecture"
fi

echo ""
echo "════════════════════════════════"
echo "Results: $PASS passed, $FAIL failed, $TOTAL total"
echo "════════════════════════════════"

if [[ "$FAIL" -gt 0 ]]; then
    exit 1
fi
exit 0

#!/usr/bin/env bash
set -euo pipefail

# ── Flash PAI ISO to USB ──────────────────────────────────────────────
# Usage: sudo ./scripts/flash-usb.sh /dev/sdX [path/to/image.iso]
#
# Without an ISO path the script flashes the image this checkout built:
# live-image-<arch>.hybrid.iso in the build directory (native build) or in
# output/ (Docker build).
# ──────────────────────────────────────────────────────────────────────

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ $# -lt 1 ]]; then
    echo "Usage: sudo $0 /dev/sdX [path/to/image.iso]"
    echo ""
    echo "Available USB drives:"
    lsblk -d -o NAME,SIZE,MODEL,TRAN | grep -E 'usb|removable' || lsblk -d -o NAME,SIZE,MODEL
    exit 1
fi

DEVICE="$1"

if [[ $EUID -ne 0 ]]; then
    echo "ERROR: Requires root. Run: sudo $0 $*"
    exit 1
fi

if [[ $# -ge 2 ]]; then
    ISO="$2"
    if [[ ! -f "$ISO" ]]; then
        echo "ERROR: $ISO not found."
        exit 1
    fi
else
    CANDIDATES=()
    for candidate in \
        "$SCRIPT_DIR"/live-image-*.hybrid.iso \
        "$SCRIPT_DIR"/output/live-image-*.hybrid.iso \
        "$SCRIPT_DIR"/pai.iso; do
        if [[ -f "$candidate" ]]; then
            CANDIDATES+=("$candidate")
        fi
    done
    if [[ ${#CANDIDATES[@]} -eq 0 ]]; then
        echo "ERROR: No PAI ISO found. Looked for live-image-*.hybrid.iso in"
        echo "       $SCRIPT_DIR and $SCRIPT_DIR/output."
        echo "       Run ./build.sh first, or pass the ISO path: sudo $0 $DEVICE path/to/image.iso"
        exit 1
    fi
    if [[ ${#CANDIDATES[@]} -gt 1 ]]; then
        echo "ERROR: More than one PAI ISO found. Pass the one to flash:"
        for candidate in "${CANDIDATES[@]}"; do
            echo "       sudo $0 $DEVICE $candidate"
        done
        exit 1
    fi
    ISO="${CANDIDATES[0]}"
fi

if [[ ! -b "$DEVICE" ]]; then
    echo "ERROR: $DEVICE is not a block device."
    exit 1
fi

# Safety check — don't flash to a mounted partition
if mount | grep -q "$DEVICE"; then
    echo "WARNING: $DEVICE appears to be mounted. Unmounting..."
    umount "${DEVICE}"* 2>/dev/null || true
fi

echo ""
echo "════════════════════════════════════════════"
echo "  Target: $DEVICE"
echo "  Source: $ISO ($(du -h "$ISO" | cut -f1))"
echo "════════════════════════════════════════════"
echo ""
echo "  THIS WILL ERASE ALL DATA ON $DEVICE"
echo ""
read -rp "  Type YES to continue: " CONFIRM

if [[ "$CONFIRM" != "YES" ]]; then
    echo "Aborted."
    exit 0
fi

echo "Flashing..."
dd if="$ISO" of="$DEVICE" bs=4M status=progress oflag=sync

echo ""
echo "Done. You can now boot from $DEVICE."
sync

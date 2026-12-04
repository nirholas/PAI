#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Tests for scripts/flash-usb.sh and its arm64 twin: the helper has to find the
# image that build.sh actually produces.
# Run: bash scripts/flash-usb.sh.tests.sh
#
# flash-usb.sh insists on root, so the tests run it under fakeroot (unless
# already root). Every case stops at the block-device check: the target is
# /dev/null, which is a character device, so nothing is ever written.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

if [[ $EUID -eq 0 ]]; then
    AS_ROOT=()
elif command -v fakeroot >/dev/null 2>&1; then
    AS_ROOT=(fakeroot)
else
    echo "flash-usb.sh.tests.sh needs root or fakeroot (apt-get install fakeroot)." >&2
    exit 2
fi

PASS=0
FAIL=0
TOTAL=0

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
OUT="$WORK/out"

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); TOTAL=$((TOTAL + 1)); }
fail() {
    echo "  FAIL: $1"
    echo "        output: $(tail -n 3 "$OUT" | tr '\n' '|')"
    FAIL=$((FAIL + 1)); TOTAL=$((TOTAL + 1))
}
out_has() { grep -qE -- "$1" "$OUT"; }

# new_tree <name> <source script>: a checkout-shaped sandbox holding only the
# script, so each case controls which images exist next to it.
new_tree() {
    local tree="$WORK/$1"
    mkdir -p "$tree/scripts"
    cp "$2" "$tree/scripts/flash-usb.sh"
    echo "$tree"
}

# run <tree> [args...]
run() {
    local tree="$1"
    shift
    set +e
    "${AS_ROOT[@]}" bash "$tree/scripts/flash-usb.sh" "$@" > "$OUT" 2>&1 < /dev/null
    RC=$?
    set -e
}

# check_script <label> <source script> <arch>
check_script() {
    local label="$1" source="$2" arch="$3"
    local iso="live-image-$arch.hybrid.iso"
    local tree

    echo ""
    echo "=== $label ==="

    tree="$(new_tree "$arch-root" "$source")"
    echo "image" > "$tree/$iso"
    run "$tree" /dev/null
    if out_has "/dev/null is not a block device"; then
        pass "finds $iso left in the build directory by a native build"
    else
        fail "finds $iso left in the build directory by a native build"
    fi

    tree="$(new_tree "$arch-output" "$source")"
    mkdir -p "$tree/output"
    echo "image" > "$tree/output/$iso"
    run "$tree" /dev/null
    if out_has "/dev/null is not a block device"; then
        pass "finds output/$iso written by the Docker build"
    else
        fail "finds output/$iso written by the Docker build"
    fi

    tree="$(new_tree "$arch-explicit" "$source")"
    echo "image" > "$WORK/$arch-elsewhere.iso"
    run "$tree" /dev/null "$WORK/$arch-elsewhere.iso"
    if out_has "/dev/null is not a block device"; then
        pass "accepts an explicit ISO path as the second argument"
    else
        fail "accepts an explicit ISO path as the second argument"
    fi

    run "$tree" /dev/null "$WORK/missing.iso"
    if [[ "$RC" -ne 0 ]] && out_has "$WORK/missing.iso not found"; then
        pass "an explicit ISO path that does not exist is reported"
    else
        fail "an explicit ISO path that does not exist is reported"
    fi

    tree="$(new_tree "$arch-empty" "$source")"
    run "$tree" /dev/null
    if [[ "$RC" -ne 0 ]] && out_has "No PAI ISO found" && out_has "live-image-.*hybrid\.iso"; then
        pass "with nothing built, names the image it looked for"
    else
        fail "with nothing built, names the image it looked for"
    fi

    tree="$(new_tree "$arch-both" "$source")"
    mkdir -p "$tree/output"
    echo "native" > "$tree/$iso"
    echo "docker" > "$tree/output/$iso"
    run "$tree" /dev/null
    if [[ "$RC" -ne 0 ]] && out_has "More than one PAI ISO found" && out_has "output/$iso"; then
        pass "with two builds present, refuses to guess and lists both"
    else
        fail "with two builds present, refuses to guess and lists both"
    fi
}

check_script "scripts/flash-usb.sh" "$REPO_ROOT/scripts/flash-usb.sh" amd64
check_script "arm64/scripts/flash-usb.sh" "$REPO_ROOT/arm64/scripts/flash-usb.sh" arm64

echo ""
echo "=== copies ==="
: > "$OUT"
if cmp -s "$REPO_ROOT/scripts/flash-usb.sh" "$REPO_ROOT/arm64/scripts/flash-usb.sh"; then
    pass "scripts/flash-usb.sh and arm64/scripts/flash-usb.sh are identical"
else
    fail "scripts/flash-usb.sh and arm64/scripts/flash-usb.sh are identical"
fi

echo ""
echo "════════════════════════════════"
echo "Results: $PASS passed, $FAIL failed, $TOTAL total"
echo "════════════════════════════════"

if [[ "$FAIL" -gt 0 ]]; then
    exit 1
fi
exit 0

#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Tests for scripts/pai, the POSIX sh wrapper around flash.sh and try.sh.
# Run: bash scripts/pai.tests.sh
#
# The wrapper is run with dash when it is installed, because that is what
# /bin/sh is on Debian and Ubuntu and it is where a bash-only construct in
# the hand-off to flash.sh or try.sh shows up.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if command -v dash >/dev/null 2>&1; then
    POSIX_SH="dash"
else
    POSIX_SH="sh"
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
    echo "        exit: $RC"
    echo "        output: $(tail -n 3 "$OUT" | tr '\n' '|')"
    FAIL=$((FAIL + 1)); TOTAL=$((TOTAL + 1))
}
check() { # check <description> <command...>
    local description="$1"
    shift
    if "$@"; then pass "$description"; else fail "$description"; fi
}
out_has() { grep -qE -- "$1" "$OUT"; }
exit_is() { [[ "$RC" -eq "$1" ]]; }

# run <pai path> [args...]
run() {
    local pai="$1"
    shift
    set +e
    HOME="$WORK/home" "$POSIX_SH" "$pai" "$@" > "$OUT" 2>&1 < /dev/null
    RC=$?
    set -e
}

echo "=== git checkout layout (scripts/pai next to flash.sh and try.sh), run with $POSIX_SH ==="

run "$SCRIPT_DIR/pai" help
check "pai help exits 0" exit_is 0
check "pai help lists the flash command" out_has "^  flash "

run "$SCRIPT_DIR/pai" try --version
check "pai try --version reaches try.sh" out_has "^try.sh [0-9]+\.[0-9]+\.[0-9]+$"
check "pai try --version exits 0" exit_is 0

run "$SCRIPT_DIR/pai" try --ram 1024
check "pai try passes options through to try.sh" out_has "4 GiB minimum"
check "pai try returns try.sh's exit code" exit_is 1

run "$SCRIPT_DIR/pai" flash -h
check "pai flash -h reaches flash.sh" out_has "--local-iso PATH"
check "pai flash -h exits 0" exit_is 0

run "$SCRIPT_DIR/pai" flash --help
check "pai flash --help shows flash.sh's options" out_has "--local-iso PATH"

run "$SCRIPT_DIR/pai" try --help
check "pai try --help shows try.sh's options" out_has "--iso <path>"

run "$SCRIPT_DIR/pai" flash --skip-verify
check "pai flash passes options through to flash.sh" out_has "--skip-verify requires --force"
check "pai flash returns flash.sh's exit code" exit_is 1

echo ""
echo "=== packaged layout (bin/pai with libexec/pai/*.sh, as Homebrew installs it) ==="

mkdir -p "$WORK/prefix/bin" "$WORK/prefix/libexec/pai"
cp "$SCRIPT_DIR/pai" "$WORK/prefix/bin/pai"
cp "$SCRIPT_DIR/flash.sh" "$SCRIPT_DIR/try.sh" "$WORK/prefix/libexec/pai/"

run "$WORK/prefix/bin/pai" try --version
check "pai try --version reaches libexec/pai/try.sh" out_has "^try.sh [0-9]+\.[0-9]+\.[0-9]+$"

run "$WORK/prefix/bin/pai" flash -h
check "pai flash -h reaches libexec/pai/flash.sh" out_has "--local-iso PATH"

rm "$WORK/prefix/libexec/pai/flash.sh"
run "$WORK/prefix/bin/pai" flash
check "a missing flash.sh is reported" out_has "flash.sh not found"
check "a missing flash.sh exits 1" exit_is 1

echo ""
echo "════════════════════════════════"
echo "Results: $PASS passed, $FAIL failed, $TOTAL total"
echo "════════════════════════════════"

if [[ "$FAIL" -gt 0 ]]; then
    exit 1
fi
exit 0

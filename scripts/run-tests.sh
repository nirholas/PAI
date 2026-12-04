#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Runs every test suite that needs neither root, Docker nor a network
# connection. Use it to check a fresh checkout or a change before a PR.
# Run: bash scripts/run-tests.sh
#
# Needs bash and node. The flasher suites also need fakeroot (unless run as
# root) and util-linux's script and setsid; a suite that lacks a tool exits 2
# and is reported as "not run" rather than failed.
#
# Exit codes:
#   0  every suite ran and passed
#   1  at least one suite failed
#   2  nothing failed, but at least one suite could not run
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT" || exit 1

SUITES=(
    "bash scripts/build.sh.tests.sh"
    "bash scripts/flash.sh.tests.sh"
    "bash scripts/flash-usb.sh.tests.sh"
    "bash scripts/try.sh.tests.sh"
    "bash scripts/pai.tests.sh"
    "node scripts/test-doc-links.mjs"
    "node scripts/test-imager-manifest.mjs"
)

LOG_DIR="$(mktemp -d)"
trap 'rm -rf "$LOG_DIR"' EXIT

PASSED=()
FAILED=()
NOT_RUN=()

for suite in "${SUITES[@]}"; do
    log="$LOG_DIR/$(echo "$suite" | tr -c 'A-Za-z0-9' '_').log"
    printf '%-42s ' "$suite"
    read -r -a cmd <<< "$suite"
    if ! command -v "${cmd[0]}" >/dev/null 2>&1; then
        echo "NOT RUN (${cmd[0]} is not installed)"
        NOT_RUN+=("$suite")
        continue
    fi
    "${cmd[@]}" > "$log" 2>&1
    rc=$?
    case "$rc" in
        0)
            echo "ok"
            PASSED+=("$suite")
            ;;
        2)
            echo "NOT RUN ($(tail -n 1 "$log"))"
            NOT_RUN+=("$suite")
            ;;
        *)
            echo "FAILED (exit $rc)"
            FAILED+=("$suite")
            grep -E "FAIL" "$log" | sed 's/^/    /'
            ;;
    esac
done

echo ""
echo "${#PASSED[@]} passed, ${#FAILED[@]} failed, ${#NOT_RUN[@]} not run"

if [[ ${#FAILED[@]} -gt 0 ]]; then
    echo "Re-run a failing suite on its own to see its full output."
    exit 1
fi
if [[ ${#NOT_RUN[@]} -gt 0 ]]; then
    exit 2
fi
exit 0

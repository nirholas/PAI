#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Tests for build.sh and arm64/build.sh: the ISO that `lb binary` writes must
# reach the directory the README tells users to bind-mount, otherwise
# `docker run --rm` throws the image away with the container.
# Run: bash scripts/build.sh.tests.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

PASS=0
FAIL=0
TOTAL=0

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); TOTAL=$((TOTAL + 1)); }
fail() { echo "  FAIL: $1"; FAIL=$((FAIL + 1)); TOTAL=$((TOTAL + 1)); }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# ─── Stand-in for live-build ──────────────────────────────────────────────────
# Building a real image needs root, debootstrap and several GB of downloads.
# These tests only exercise what build.sh does around live-build, so `lb` is
# replaced by a script that honours the one contract build.sh depends on:
# `lb binary` leaves live-image-<arch>.hybrid.iso in the working directory,
# where <arch> is whatever `lb config --architectures` was given.
FAKE_BIN="$WORK/bin"
mkdir -p "$FAKE_BIN"
cat > "$FAKE_BIN/lb" <<'LB'
#!/usr/bin/env bash
set -euo pipefail
stage="${1:-}"
shift || true
case "$stage" in
    config)
        while [[ $# -gt 0 ]]; do
            if [[ "$1" == "--architectures" ]]; then
                echo "$2" > .lb-arch
            fi
            shift
        done
        ;;
    bootstrap|chroot)
        mkdir -p chroot/var/lib/apt/lists chroot/usr/share/locale chroot/usr/share/i18n/locales
        ;;
    binary)
        if [[ "${FAKE_LB_NO_ISO:-}" != "1" ]]; then
            echo "iso built for $(cat .lb-arch)" > "live-image-$(cat .lb-arch).hybrid.iso"
        fi
        ;;
esac
LB
chmod +x "$FAKE_BIN/lb"

# run_build <build.sh> <sandbox> [VAR=value ...]
# Runs the build script from inside the sandbox. Prints its exit code.
run_build() {
    local script="$1" sandbox="$2"
    shift 2
    mkdir -p "$sandbox"
    set +e
    (cd "$sandbox" && env -u PAI_OUTPUT_DIR "$@" PATH="$FAKE_BIN:$PATH" bash "$script") \
        > "$sandbox.log" 2>&1
    local rc=$?
    set -e
    echo "$rc"
}

# check_build <label> <build.sh> <arch>
check_build() {
    local label="$1" script="$2" arch="$3"
    local iso="live-image-$arch.hybrid.iso"
    local sandbox rc

    echo ""
    echo "=== $label: ISO export ==="

    sandbox="$WORK/$arch-export"
    rc=$(run_build "$script" "$sandbox" "PAI_OUTPUT_DIR=$WORK/$arch-out")
    if [[ "$rc" -eq 0 ]]; then
        pass "build exits 0 with PAI_OUTPUT_DIR set"
    else
        fail "build exits 0 with PAI_OUTPUT_DIR set (got $rc: $(tail -n 3 "$sandbox.log" | tr '\n' ' '))"
    fi
    if [[ -f "$WORK/$arch-out/$iso" ]] && cmp -s "$sandbox/$iso" "$WORK/$arch-out/$iso"; then
        pass "$iso is copied into PAI_OUTPUT_DIR"
    else
        fail "$iso is copied into PAI_OUTPUT_DIR (directory holds: $(ls "$WORK/$arch-out" 2>/dev/null | tr '\n' ' '))"
    fi
    if [[ -f "$sandbox/$iso" ]]; then
        pass "$iso also stays in the build directory (native and cloud builds read it there)"
    else
        fail "$iso also stays in the build directory"
    fi

    sandbox="$WORK/$arch-native"
    rc=$(run_build "$script" "$sandbox")
    if [[ "$rc" -eq 0 && -f "$sandbox/$iso" && ! -e "$sandbox/output" ]]; then
        pass "without PAI_OUTPUT_DIR the build succeeds and copies nothing"
    else
        fail "without PAI_OUTPUT_DIR the build succeeds and copies nothing (exit $rc)"
    fi

    sandbox="$WORK/$arch-noiso"
    rc=$(run_build "$script" "$sandbox" "PAI_OUTPUT_DIR=$WORK/$arch-noiso-out" "FAKE_LB_NO_ISO=1")
    if [[ "$rc" -ne 0 ]] && grep -q "$iso" "$sandbox.log"; then
        pass "a build that produces no ISO fails and names the missing file"
    else
        fail "a build that produces no ISO fails and names the missing file (exit $rc)"
    fi
}

# docker_output_dir <Dockerfile>: the PAI_OUTPUT_DIR the image exports.
docker_output_dir() {
    sed -n 's/^ENV[[:space:]]\{1,\}PAI_OUTPUT_DIR[=[:space:]]\{1,\}\([^[:space:]]\{1,\}\).*$/\1/p' "$1" | tail -n 1
}

# documented_mounts <doc> <image>: container side of every `-v host:container`
# on a `docker run ... <image>` line, one per line. Joins backslash-continued
# commands first so the README's multi-line form is covered too.
documented_mounts() {
    sed -e ':a' -e '/\\$/N; s/\\\n//; ta' "$1" \
        | grep -E "docker run .*[[:space:]]$2([[:space:]]|\$)" \
        | grep -oE -- '-v[[:space:]]+"?[^[:space:]"]+:[^[:space:]"]+' \
        | sed -E 's/.*:([^:]+)$/\1/' \
        | sort -u
}

# check_docs <label> <Dockerfile> <image> <doc>...
check_docs() {
    local label="$1" dockerfile="$2" image="$3"
    shift 3
    local exported doc mounts
    exported="$(docker_output_dir "$dockerfile")"

    echo ""
    echo "=== $label: documented mount matches the image ==="

    if [[ -n "$exported" ]]; then
        pass "${dockerfile#"$REPO_ROOT"/} exports PAI_OUTPUT_DIR ($exported)"
    else
        fail "${dockerfile#"$REPO_ROOT"/} exports PAI_OUTPUT_DIR"
    fi

    for doc in "$@"; do
        mounts="$(documented_mounts "$doc" "$image" | tr '\n' ' ' | sed 's/ $//')"
        if [[ -n "$mounts" && "$mounts" == "$exported" ]]; then
            pass "${doc#"$REPO_ROOT"/} mounts $exported for $image"
        else
            fail "${doc#"$REPO_ROOT"/} mounts '$mounts' for $image, image exports '$exported'"
        fi
    done
}

check_build "amd64 (build.sh)" "$REPO_ROOT/build.sh" amd64
check_build "arm64 (arm64/build.sh)" "$REPO_ROOT/arm64/build.sh" arm64

check_docs "amd64" "$REPO_ROOT/Dockerfile.build" pai-builder \
    "$REPO_ROOT/README.md" \
    "$REPO_ROOT/docs/src/build-in-cloud.md"
check_docs "arm64" "$REPO_ROOT/arm64/Dockerfile.build" pai-builder-arm64 \
    "$REPO_ROOT/arm64/README.md"

# ─── File modes ───────────────────────────────────────────────────────────────
# live-build copies includes into the image with the mode they have on disk,
# and the Dockerfiles only chmod a hand-picked list. Anything that has to run
# must therefore be executable in git itself, or a native build ships it as a
# plain file.
echo ""
echo "=== hooks and installed tools are executable in git ==="

NOT_EXECUTABLE="$(git -C "$REPO_ROOT" ls-files -s -- \
        'config/hooks/live' 'arm64/config/hooks/live' 'shared/hooks/live' \
        'desktop/config/hooks/live' 'web/config/hooks/live' \
        'config/includes.chroot_after_packages/usr/local/bin' \
        'arm64/config/includes.chroot_after_packages/usr/local/bin' \
        'shared/includes/usr/local/bin' \
        'desktop/config/includes.chroot_after_packages/usr/local/bin' \
        'web/config/includes.chroot_after_packages/usr/local/bin' \
    | awk '$1 == "100644" { print $4 }')"
if [[ -z "$NOT_EXECUTABLE" ]]; then
    pass "every build hook and /usr/local/bin tool has the executable bit"
else
    fail "every build hook and /usr/local/bin tool has the executable bit (missing on: $(echo "$NOT_EXECUTABLE" | tr '\n' ' '))"
fi

# ─── Firewall hook ────────────────────────────────────────────────────────────
# `ufw --force reset` leaves ENABLED=no in /etc/ufw/ufw.conf, and with that
# setting ufw.service starts at boot and loads nothing. The hook cannot run
# `ufw enable` (it would load rules into the build host's kernel), so it has to
# flip the setting itself. Debian also enables ssh.service as soon as
# openssh-server is installed, so the hook has to mask it for the README's
# "no SSH server enabled by default" to hold. Every build tree needs both.
echo ""
echo "=== firewall hook: on at boot, SSH off, in every build tree ==="

FIREWALL_HOOKS=(
    "config/hooks/live/0500-firewall.hook.chroot"
    "arm64/config/hooks/live/0500-firewall.hook.chroot"
    "shared/hooks/live/0500-firewall.hook.chroot"
)
for hook in "${FIREWALL_HOOKS[@]}"; do
    code="$(grep -v '^[[:space:]]*#' "$REPO_ROOT/$hook")"
    if grep -qE "sed -i .*ENABLED=yes.* /etc/ufw/ufw\.conf" <<< "$code"; then
        pass "$hook sets ENABLED=yes so UFW loads its rules at boot"
    else
        fail "$hook sets ENABLED=yes so UFW loads its rules at boot"
    fi
    if grep -q "ufw default deny incoming" <<< "$code"; then
        pass "$hook denies incoming connections by default"
    else
        fail "$hook denies incoming connections by default"
    fi
    if grep -q "systemctl mask ssh.service" <<< "$code" && grep -q "systemctl mask ssh.socket" <<< "$code"; then
        pass "$hook masks the SSH server"
    else
        fail "$hook masks the SSH server"
    fi
    if grep -qE "(^|[[:space:];&|])ufw (--force )?enable" <<< "$code"; then
        fail "$hook does not run 'ufw enable' against the build host's kernel"
    else
        pass "$hook does not run 'ufw enable' against the build host's kernel"
    fi
done
if cmp -s "$REPO_ROOT/${FIREWALL_HOOKS[0]}" "$REPO_ROOT/${FIREWALL_HOOKS[1]}" \
    && cmp -s "$REPO_ROOT/${FIREWALL_HOOKS[0]}" "$REPO_ROOT/${FIREWALL_HOOKS[2]}"; then
    pass "the three copies of the firewall hook are identical"
else
    fail "the three copies of the firewall hook are identical"
fi

echo ""
echo "════════════════════════════════"
echo "Results: $PASS passed, $FAIL failed, $TOTAL total"
echo "════════════════════════════════"

if [[ "$FAIL" -gt 0 ]]; then
    exit 1
fi
exit 0

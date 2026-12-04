#!/usr/bin/env bash
set -euo pipefail

echo "Cleaning previous build..."
lb clean --purge 2>/dev/null || true

lb config \
    --mode debian \
    --distribution bookworm \
    --parent-mirror-bootstrap http://deb.debian.org/debian \
    --parent-mirror-chroot-security http://deb.debian.org/debian-security \
    --mirror-bootstrap http://deb.debian.org/debian \
    --mirror-chroot-security http://deb.debian.org/debian-security \
    --archive-areas "main contrib non-free non-free-firmware" \
    --bootappend-live "boot=live components splash persistence persistence-encryption=luks locales=en_US.UTF-8 keyboard-layouts=us hostname=pai username=pai user-fullname=PAI live-config.user-default-groups=audio,cdrom,dialout,floppy,video,plugdev,netdev,powerdev,scanner,bluetooth,debian-tor,sudo,render,input" \
    --architectures arm64 \
    --binary-images iso-hybrid \
    --memtest none \
    --apt-indices false \
    --apt-secure false \
    --cache false \
    --bootloaders grub-efi \
    --iso-application "PAI" \
    --iso-publisher "PAI" \
    --iso-volume "PAI"

echo ""
echo "════════════════════════════════════════════"
echo "  Building PAI ARM64 live ISO..."
echo "════════════════════════════════════════════"
echo ""

lb bootstrap

echo "[pai] Cleaning chroot apt lists to avoid Docker overlay GPG errors..."
rm -rf chroot/var/lib/apt/lists/*
mkdir -p chroot/var/lib/apt/lists/partial

lb chroot

echo "[pai] Freeing disk space before binary stage..."
# Remove apt caches (huge space savings)
rm -rf chroot/var/cache/apt/archives/*.deb
rm -rf chroot/var/cache/apt/archives/partial/*
rm -rf chroot/var/lib/apt/lists/*
mkdir -p chroot/var/lib/apt/lists/partial

# Remove docs, man pages, locale data we don't need
rm -rf chroot/usr/share/doc/*
rm -rf chroot/usr/share/man/*
rm -rf chroot/usr/share/info/*
# Remove non-English locales
find chroot/usr/share/locale/ -maxdepth 1 -mindepth 1 -type d ! -name 'en' ! -name 'en_US' -exec rm -rf {} + 2>/dev/null || true
find chroot/usr/share/i18n/locales/ -maxdepth 1 -mindepth 1 ! -name 'en_US' ! -name 'POSIX' -exec rm -rf {} + 2>/dev/null || true

# Remove build caches
rm -rf chroot/tmp/*
rm -rf chroot/var/tmp/*
rm -rf chroot/root/.cache/*

# Remove live-build download cache
rm -rf cache/packages.chroot/ cache/packages.binary/ cache/contents.chroot/

# Remove whisper.cpp source (binary already built)
rm -rf chroot/opt/whisper.cpp/.git chroot/opt/whisper.cpp/samples chroot/opt/whisper.cpp/tests

# Remove Ollama GPU libs (CPU-only live USB)
rm -rf chroot/usr/local/lib/ollama/cuda_v12/
rm -rf chroot/usr/local/lib/ollama/cuda_v13/
rm -rf chroot/usr/local/lib/ollama/mlx_cuda_v13/
rm -rf chroot/usr/local/lib/ollama/vulkan/
rm -rf chroot/usr/local/lib/ollama/rocm/

# Remove Go/Rust download caches
rm -rf chroot/opt/cargo/registry/cache/*
rm -rf chroot/root/.rustup/tmp/*

# Remove nodesource apt repo cache
rm -rf chroot/var/cache/apt/srcpkgcache.bin chroot/var/cache/apt/pkgcache.bin

# Remove ALL caches
rm -rf cache/

# Show space before binary stage
echo "[pai] Disk usage after cleanup:"
df -h / | tail -1
du -sh chroot/ || true

lb binary

# ── Export the ISO ─────────────────────────────────────────────────────────
# lb binary leaves the image in the working directory. Native and cloud
# builds pick it up from there. Inside the Docker builder that directory is
# discarded with the container, so Dockerfile.build sets PAI_OUTPUT_DIR to
# the bind-mounted output directory and the image is copied out to it.
ISO="live-image-arm64.hybrid.iso"
if [[ ! -f "$ISO" ]]; then
    echo "[pai] ERROR: lb binary finished but $ISO was not produced" >&2
    exit 1
fi
if [[ -n "${PAI_OUTPUT_DIR:-}" ]]; then
    mkdir -p "$PAI_OUTPUT_DIR"
    cp -f "$ISO" "$PAI_OUTPUT_DIR/"
    (cd "$PAI_OUTPUT_DIR" && sha256sum "$ISO" > "$ISO.sha256")
    echo "[pai] ISO exported to $PAI_OUTPUT_DIR/$ISO"
    echo "[pai] SHA256: $(cut -d' ' -f1 "$PAI_OUTPUT_DIR/$ISO.sha256")"
else
    echo "[pai] ISO built: $PWD/$ISO"
fi

# ── Raspberry Pi Imager artifacts ──────────────────────────────────────────
# The arm64 ISO built above is UEFI/grub-efi — it boots a Pi only via uboot
# shims. Raspberry Pi Imager consumes a raw .img.xz with a FAT32
# /boot/firmware + ext4 root partition layout. If a raw Pi image is present
# at ./pai-*-arm64.img next to this build, package it for dist/; otherwise
# log a pointer so gen-imager-manifest.mjs emits the pending manifest.
# See docs/src/advanced/building-from-source.md (§ "Raspberry Pi image").
RAW_IMG=$(ls ./pai-*-arm64.img 2>/dev/null | head -n1 || true)
if [[ -n "${RAW_IMG}" ]]; then
    echo "[pai] packaging Pi Imager artifacts from ${RAW_IMG}"
    ../scripts/package-arm64-img.sh "${RAW_IMG}" || \
        echo "[pai] WARN: package-arm64-img.sh failed, skipping Imager assets"
else
    echo "[pai] no raw Pi .img artifact present; Imager manifest will stay in 'pending' state"
    echo "[pai] (see docs/src/advanced/building-from-source.md § Raspberry Pi image)"
fi

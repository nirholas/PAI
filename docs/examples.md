# PAI examples

Copy-paste snippets for building, trying and flashing PAI. Run them from the root of a checkout unless a snippet says otherwise.

## Build the amd64 ISO

```bash
git clone https://github.com/nirholas/PAI.git && cd PAI
docker build -f Dockerfile.build -t pai-builder .
docker run --privileged --rm -v "$PWD/output:/output" pai-builder
# ISO appears at output/live-image-amd64.hybrid.iso, checksum next to it
```

## Build the ARM64 ISO

```bash
cd arm64
docker build -f Dockerfile.build -t pai-builder-arm64 .
docker run --privileged --rm -v "$PWD/output:/pai/output" pai-builder-arm64
# ISO appears at arm64/output/live-image-arm64.hybrid.iso
```

On an x86 host, register QEMU binfmt handlers first and pass `--platform linux/arm64` to both commands. See [arm64/README.md](https://github.com/nirholas/PAI/blob/main/arm64/README.md).

## Verify the ISO you built

```bash
cd output && sha256sum -c live-image-amd64.hybrid.iso.sha256
```

## Boot the ISO in a VM

```bash
bash scripts/try.sh --iso output/live-image-amd64.hybrid.iso
```

More memory and CPUs, on a different host port:

```bash
bash scripts/try.sh --iso output/live-image-amd64.hybrid.iso --ram 16384 --cpus 8 --port 9090
```

Or with QEMU directly:

```bash
qemu-system-x86_64 \
  -cdrom output/live-image-amd64.hybrid.iso \
  -m 4096 \
  -smp 2 \
  -enable-kvm    # Linux only; omit on macOS/Windows
```

## Flash the ISO you built

```bash
sudo bash scripts/flash.sh --local-iso output/live-image-amd64.hybrid.iso
```

With the checksum checked before anything is erased:

```bash
sudo bash scripts/flash.sh \
  --local-iso output/live-image-amd64.hybrid.iso \
  --sha256 "$(cut -d' ' -f1 output/live-image-amd64.hybrid.iso.sha256)"
```

## Flash by hand with dd (Linux)

```bash
# Find your USB device
lsblk -d -o NAME,SIZE,MODEL,TRAN | grep usb

# Unmount if mounted
sudo umount /dev/sdX*

# Flash (replace /dev/sdX with your USB device)
sudo dd if=output/live-image-amd64.hybrid.iso of=/dev/sdX bs=4M status=progress && sync
```

## Download and flash a published ISO

These work once an ISO is published. Until then the script stops and tells you to use `--local-iso`.

```bash
curl -fsSL https://raw.githubusercontent.com/nirholas/pai/main/scripts/flash.sh | sudo bash
```

For an ARM64 machine:

```bash
curl -fsSL https://raw.githubusercontent.com/nirholas/pai/main/scripts/flash.sh | sudo bash -s -- --arch arm64
```

## Inside PAI

```bash
# Route all traffic through Tor, and turn it off again
sudo pai-privacy on
sudo pai-privacy off

# Pull another model and chat from the terminal
ollama pull llama3.1
ollama run llama3.1 "Explain quantum computing in simple terms"
```

Every snippet above matches the [repository documentation](https://github.com/nirholas/PAI#readme).

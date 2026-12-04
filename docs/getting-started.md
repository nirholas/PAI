# Getting started with PAI

Private AI on a bootable USB drive: a Debian 12 live system that runs Ollama and a chat UI locally and leaves nothing behind on the host.

Prebuilt ISOs are not published yet, so getting started means building the ISO from source. The whole path is five steps.

## What you need

- A Linux x86_64 machine with Docker that can run `--privileged` containers
- About 32 GB of free disk for the build
- A USB drive of 16 GB or more (the v0.1.0 images were 8 to 9 GB)
- For the checks in step 2: `bash`, `node`, and `fakeroot`

## 1. Get the source

```bash
git clone https://github.com/nirholas/PAI.git
cd PAI
```

## 2. Check your checkout

This runs every test suite that needs neither root, Docker nor a network connection. It takes a minute or two and changes nothing on your machine:

```bash
bash scripts/run-tests.sh
```

Every line should end in `ok`. A suite reported as `NOT RUN` is missing a tool and says which one.

## 3. Build the ISO

```bash
docker build -f Dockerfile.build -t pai-builder .
docker run --privileged --rm -v "$PWD/output:/output" pai-builder
ls -lh output/
```

The build ends with `[pai] ISO exported to /output/live-image-amd64.hybrid.iso` and leaves two files in `output/`: the ISO and its `.sha256`. The `-v` mount matters: without it the ISO is discarded with the container.

## 4. Try it in a VM (optional)

```bash
bash scripts/try.sh --iso output/live-image-amd64.hybrid.iso
```

The script offers to install QEMU if it is missing, boots the ISO, and Firefox inside the VM opens the chat UI.

## 5. Flash a USB drive

```bash
sudo bash scripts/flash.sh --local-iso output/live-image-amd64.hybrid.iso
```

The script lists the drives attached over USB, asks which one to use, and makes you type `YES` before it erases anything. Then reboot, pick the USB drive from the boot menu (F12, F2 or DEL on most machines), and PAI starts.

## Next steps

- [Examples](./examples.md) has more copy-paste snippets.
- The [README](https://github.com/nirholas/PAI#readme) is the complete reference.
- The [ARM64 build](https://github.com/nirholas/PAI/tree/main/arm64) has its own Dockerfile and build script.
- Found a problem? [Open an issue](https://github.com/nirholas/PAI/issues).

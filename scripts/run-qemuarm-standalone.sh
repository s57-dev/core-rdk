#!/usr/bin/env bash
# Boot a prebuilt Core RDK qemuarm image directly with host qemu-system-arm
# (no Docker, kas, or Yocto build tree required).
#
# Usage:
#   ./run-qemuarm.sh [options]
#
# Options:
#   --headless            Run without graphics (serial console on stdio)
#   --no-snapshot         Persist rootfs writes to images/core-rdk-image-qemuarm.ext4
#   --images-dir <dir>    Directory containing zImage and core-rdk-image-qemuarm.ext4
#   --ssh-port <port>     Host port forwarded to guest SSH :22 (default: 2222)
#   --mem <MB>            Guest RAM in MB (default: 1024)
#   --smp <N>             Number of guest vCPUs (default: 4)
#   -h, --help            Show this help

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

HEADLESS=0
SNAPSHOT=1
IMAGES_DIR=""
SSH_PORT=2222
MEM_MB=1024
SMP=4

usage() {
    sed -n '2,16p' "$0" | sed 's/^# \?//'
    exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --headless|--nographic) HEADLESS=1 ;;
        --no-snapshot) SNAPSHOT=0 ;;
        --images-dir)
            shift
            IMAGES_DIR="${1:-}"
            ;;
        --ssh-port)
            shift
            SSH_PORT="${1:-}"
            ;;
        --mem)
            shift
            MEM_MB="${1:-}"
            ;;
        --smp)
            shift
            SMP="${1:-}"
            ;;
        -h|--help) usage 0 ;;
        *)
            echo "error: unknown option: $1" >&2
            usage 2
            ;;
    esac
    shift
done

if ! command -v qemu-system-arm >/dev/null 2>&1; then
    echo "error: qemu-system-arm not found. Install it first (e.g. sudo apt install qemu-system-arm)." >&2
    exit 1
fi

if [[ -z "$IMAGES_DIR" ]]; then
    for cand in \
        "${SCRIPT_DIR}/images" \
        "${SCRIPT_DIR}/../build/tmp-glibc/deploy/images/qemuarm" \
        "${PWD}/images"
    do
        if [[ -f "${cand}/zImage" && -f "${cand}/core-rdk-image-qemuarm.ext4" ]]; then
            IMAGES_DIR="${cand}"
            break
        fi
    done
fi

if [[ -z "$IMAGES_DIR" || ! -f "${IMAGES_DIR}/zImage" || ! -f "${IMAGES_DIR}/core-rdk-image-qemuarm.ext4" ]]; then
    echo "error: could not locate zImage and core-rdk-image-qemuarm.ext4 (use --images-dir <dir>)" >&2
    exit 1
fi

KERNEL="${IMAGES_DIR}/zImage"
ROOTFS="${IMAGES_DIR}/core-rdk-image-qemuarm.ext4"

CMDLINE="root=/dev/vda rw mem=${MEM_MB}M ip=dhcp console=ttyAMA0 vmalloc=256"

ARGS=(
    -machine virt,highmem=off
    -cpu cortex-a15
    -smp "${SMP}"
    -m "${MEM_MB}"
    -kernel "${KERNEL}"
    -drive "id=disk0,file=${ROOTFS},if=none,format=raw"
    -device virtio-blk-device,drive=disk0
    -object rng-random,filename=/dev/urandom,id=rng0
    -device virtio-rng-pci,rng=rng0
    -netdev "user,id=net0,hostfwd=tcp::${SSH_PORT}-:22"
    -device virtio-net-device,netdev=net0,mac=52:54:00:12:35:02
)

if [[ "$SNAPSHOT" -eq 1 ]]; then
    ARGS+=(-snapshot)
fi

if [[ "$HEADLESS" -eq 1 ]]; then
    ARGS+=(-nographic)
else
    CMDLINE="${CMDLINE} video=Virtual-1:1280x720@60"
    ARGS+=(
        -display gtk,gl=on
        -serial mon:stdio
        -device virtio-gpu-gl-pci,edid=on,xres=1280,yres=720
        -device qemu-xhci
        -device usb-tablet
        -device usb-kbd
    )
fi

ARGS+=(-append "${CMDLINE}")

echo "Kernel: ${KERNEL}"
echo "Rootfs: ${ROOTFS}"
echo "Mode:   $([[ "$HEADLESS" -eq 1 ]] && echo headless || echo 'GTK + virgl (1280x720)')"
echo "SSH:    ssh -p ${SSH_PORT} root@localhost  (empty password)"
echo

exec qemu-system-arm "${ARGS[@]}"

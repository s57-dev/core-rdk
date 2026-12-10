#!/usr/bin/env bash
# Stage and archive QEMU ARM (qemuarm) build outputs with start-qemu.sh.
#
# Usage:
#   scripts/package-qemuarm.sh --name <artifact-name> [options]
#
# Options:
#   --name <name>         Archive base name (required), e.g. core-rdk-qemuarm-abc123
#   --build-dir <dir>     BitBake build directory (default: build)
#   --out-dir <dir>       Output directory for staging and archive (default: artifacts)
#   --commit <sha>        core-rdk commit SHA (default: git rev-parse HEAD)
#   --meta-commit <sha>   meta-core-rdk commit SHA (auto-detected if present)
#   --run-url <url>       Optional CI workflow run URL

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

NAME=""
BUILD_DIR="build"
OUT_DIR="artifacts"
COMMIT=""
META_COMMIT=""
RUN_URL=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --name)
            shift
            NAME="${1:-}"
            ;;
        --build-dir)
            shift
            BUILD_DIR="${1:-}"
            ;;
        --out-dir)
            shift
            OUT_DIR="${1:-}"
            ;;
        --commit)
            shift
            COMMIT="${1:-}"
            ;;
        --meta-commit)
            shift
            META_COMMIT="${1:-}"
            ;;
        --run-url)
            shift
            RUN_URL="${1:-}"
            ;;
        -h|--help)
            sed -n '2,13p' "$0" | sed 's/^# \?//'
            exit 0
            ;;
        *)
            echo "error: unknown option: $1" >&2
            exit 2
            ;;
    esac
    shift
done

if [[ -z "$NAME" ]]; then
    echo "error: --name is required" >&2
    exit 2
fi

if [[ -z "$COMMIT" ]]; then
    COMMIT="$(git rev-parse HEAD 2>/dev/null || echo unknown)"
fi

if [[ -z "$META_COMMIT" && -d "${ROOT}/meta-core-rdk/.git" ]]; then
    META_COMMIT="$(git -C "${ROOT}/meta-core-rdk" rev-parse HEAD 2>/dev/null || echo unknown)"
fi
META_COMMIT="${META_COMMIT:-unknown}"

IMG_DIR="${BUILD_DIR}/tmp-glibc/deploy/images/qemuarm"
if [[ ! -d "$IMG_DIR" ]]; then
    echo "error: image directory not found: ${IMG_DIR}" >&2
    exit 1
fi

STAGE_DIR="${OUT_DIR}/${NAME}"
rm -rf "$STAGE_DIR"
mkdir -p "${STAGE_DIR}/images"

resolve_required() {
    local link="$1"
    local pattern="$2"
    local dest="$3"
    if [[ -e "${IMG_DIR}/${link}" ]]; then
        cp -L "${IMG_DIR}/${link}" "${dest}"
    else
        local latest
        latest="$(ls -1t "${IMG_DIR}"/${pattern} 2>/dev/null | head -n1 || true)"
        if [[ -z "$latest" ]]; then
            echo "error: missing ${link} (or ${pattern}) in ${IMG_DIR}" >&2
            exit 1
        fi
        cp -L "${latest}" "${dest}"
    fi
}

resolve_optional() {
    local link="$1"
    local pattern="$2"
    local dest="$3"
    if [[ -e "${IMG_DIR}/${link}" ]]; then
        cp -L "${IMG_DIR}/${link}" "${dest}"
    else
        local latest
        latest="$(ls -1t "${IMG_DIR}"/${pattern} 2>/dev/null | head -n1 || true)"
        if [[ -n "$latest" ]]; then
            cp -L "${latest}" "${dest}"
        fi
    fi
}

resolve_required "core-rdk-image-qemuarm.ext4" \
    "core-rdk-image-qemuarm-*.rootfs.ext4" \
    "${STAGE_DIR}/images/core-rdk-image-qemuarm.ext4"

resolve_required "zImage" \
    "zImage--*-qemuarm-*.bin" \
    "${STAGE_DIR}/images/zImage"

resolve_required "core-rdk-image-qemuarm.qemuboot.conf" \
    "core-rdk-image-qemuarm-*.qemuboot.conf" \
    "${STAGE_DIR}/images/core-rdk-image-qemuarm.qemuboot.conf"

resolve_optional "core-rdk-image-qemuarm.tar.bz2" \
    "core-rdk-image-qemuarm-*.rootfs.tar.bz2" \
    "${STAGE_DIR}/images/core-rdk-image-qemuarm.tar.bz2"

resolve_optional "core-rdk-image-qemuarm.manifest" \
    "core-rdk-image-qemuarm-*.rootfs.manifest" \
    "${STAGE_DIR}/images/core-rdk-image-qemuarm.manifest"

install -m 0755 scripts/run-qemuarm-standalone.sh "${STAGE_DIR}/run-qemuarm.sh"
install -m 0755 scripts/start-qemu.sh "${STAGE_DIR}/start-qemu.sh"

{
    echo "Core RDK qemuarm build"
    echo "======================"
    echo "Artifact:      ${NAME}"
    echo "core-rdk:      ${COMMIT}"
    echo "meta-core-rdk: ${META_COMMIT}"
    if [[ -n "$RUN_URL" ]]; then
        echo "Run:           ${RUN_URL}"
    fi
    echo "Built (UTC):   $(date -u +'%Y-%m-%dT%H:%M:%SZ')"
    echo
    echo "Contents:"
    echo "  run-qemuarm.sh   (standalone host QEMU launcher)"
    echo "  start-qemu.sh    (kas-container launcher for a full core-rdk workspace)"
    echo "  images/core-rdk-image-qemuarm.ext4"
    echo "  images/zImage"
    echo "  images/core-rdk-image-qemuarm.qemuboot.conf"
    if [[ -f "${STAGE_DIR}/images/core-rdk-image-qemuarm.tar.bz2" ]]; then
        echo "  images/core-rdk-image-qemuarm.tar.bz2"
    fi
    if [[ -f "${STAGE_DIR}/images/core-rdk-image-qemuarm.manifest" ]]; then
        echo "  images/core-rdk-image-qemuarm.manifest"
    fi
    echo
    echo "Quick Start (standalone, no Yocto/Docker needed):"
    echo "  sudo apt install qemu-system-arm"
    echo "  ./run-qemuarm.sh            # GTK + virgl display (1280x720)"
    echo "  ./run-qemuarm.sh --headless # serial console only"
    echo "  ssh -p 2222 root@localhost  # empty password"
    echo
    echo "Full manual: https://github.com/s57-dev/core-rdk/blob/main/docs/manual.md"
} > "${STAGE_DIR}/README.txt"

ARCHIVE="${OUT_DIR}/${NAME}.tar.gz"
SHAFILE="${ARCHIVE}.sha256"

tar -C "${OUT_DIR}" -czf "${ARCHIVE}" "${NAME}"
(
    cd "${OUT_DIR}"
    sha256sum "${NAME}.tar.gz" > "${NAME}.tar.gz.sha256"
)

ls -lah "${STAGE_DIR}" "${STAGE_DIR}/images" "${ARCHIVE}" "${SHAFILE}"

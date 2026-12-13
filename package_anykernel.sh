#!/usr/bin/env bash
# ========================================================
# Kali NetHunter AnyKernel3 Packager for SM-A325F
#
# Produces a flashable ZIP that TWRP can install.
# Layout (AK3 convention):
#   Image.gz      - kernel image (MTK boot.img has the DTB already)
#   modules/      - every compiled .ko, systemless-installed by AK3
#   tools/, META-INF/, anykernel.sh - from osm0sis/AnyKernel3
# ========================================================

set -euo pipefail

KERNEL_DIR="${1:-$(pwd)/kernel}"
OUT_DIR="${2:-$(pwd)/out}"
OUTPUT_ZIP_DIR="${3:-$(pwd)/releases}"

# Everything below cd's around; make every path absolute once, up front
# (a relative "releases" used to become scripts/releases after cd'ing).
KERNEL_DIR="$(cd "${KERNEL_DIR}" && pwd)"
OUT_DIR="$(cd "${OUT_DIR}" && pwd)"
mkdir -p "${OUTPUT_ZIP_DIR}"
OUTPUT_ZIP_DIR="$(cd "${OUTPUT_ZIP_DIR}" && pwd)"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AK3_TEMPLATE_DIR="${SCRIPT_DIR}/../anykernel3"
AK3_WORK_DIR="$(mktemp -d -t ak3_a325f_XXXXXX)"

DATE_TAG=$(date +"%Y%m%d_%H%M")
ZIP_NAME="NetHunter-Kernel-A325F-${DATE_TAG}.zip"

cleanup() { rm -rf "${AK3_WORK_DIR}"; }
trap cleanup EXIT

echo "=========================================="
echo "Preparing AnyKernel3 package..."
echo "=========================================="

git clone --depth=1 https://github.com/osm0sis/AnyKernel3.git "${AK3_WORK_DIR}" >/dev/null 2>&1

# Overlay our custom A325F anykernel.sh
cp "${AK3_TEMPLATE_DIR}/anykernel.sh" "${AK3_WORK_DIR}/anykernel.sh"

# The A325F boot image is boot.img v2: kernel + appended MTK DTB.
# AnyKernel3 flashes Image.gz/Image verbatim into the boot partition,
# so the image we ship must be exactly what the kernel produced.
IMAGE_FOUND=false
for img in "${OUT_DIR}/arch/arm64/boot/Image.gz" \
           "${OUT_DIR}/arch/arm64/boot/Image.gz-dtb" \
           "${OUT_DIR}/arch/arm64/boot/Image"; do
    if [ -f "$img" ]; then
        echo "[+] Kernel image: $img"
        cp "$img" "${AK3_WORK_DIR}/Image.gz"
        IMAGE_FOUND=true
        break
    fi
done

if [ "$IMAGE_FOUND" = false ]; then
    echo "[!] Error: no kernel image found in ${OUT_DIR}/arch/arm64/boot/"
    echo "    Build first: make Image.gz (see Compile step)"
    exit 1
fi

# Compile modules if the caller did not already do it, then install
# them into modules_install so AK3 can pick them up.
MODULES_DIR="${OUT_DIR}/modules_install"
if ! find "${OUT_DIR}" -name "*.ko" -print -quit 2>/dev/null | grep -q .; then
    echo "[!] No .ko files found - compiling modules..."
    make -C "${KERNEL_DIR}" O="${OUT_DIR}" ARCH=arm64 modules || true
fi

if find "${OUT_DIR}" -name "*.ko" -print -quit 2>/dev/null | grep -q .; then
    if [ ! -d "${MODULES_DIR}" ] || ! find "${MODULES_DIR}" -name "*.ko" -print -quit 2>/dev/null | grep -q .; then
        echo "[-] Running modules_install..."
        make -C "${KERNEL_DIR}" O="${OUT_DIR}" ARCH=arm64 \
            INSTALL_MOD_PATH="${MODULES_DIR}" modules_install
    fi
else
    echo "[!] Warning: the kernel has no modules - continuing"
fi

if [ -d "${MODULES_DIR}" ]; then
    echo "[+] Packing kernel modules..."
    # AnyKernel3's "do.systemless" path copies the whole modules/ tree
    # (kernel/*.ko + modules.dep/.alias/...) into the helper module, and
    # modprobe needs those index files, so ship the full prefix tree.
    MODULE_PREFIX="$(cd "${MODULES_DIR}/lib/modules" && ls -d */ 2>/dev/null | head -1 | tr -d /)"
    if [ -n "${MODULE_PREFIX}" ] && [ -d "${MODULES_DIR}/lib/modules/${MODULE_PREFIX}" ]; then
        mkdir -p "${AK3_WORK_DIR}/modules"
        cp -a "${MODULES_DIR}/lib/modules/${MODULE_PREFIX}/." "${AK3_WORK_DIR}/modules/"
        echo "    $(find "${AK3_WORK_DIR}/modules" -name '*.ko' | wc -l) modules (+ depmod index)"
    else
        mkdir -p "${AK3_WORK_DIR}/modules"
        find "${MODULES_DIR}" -name "*.ko" -exec cp {} "${AK3_WORK_DIR}/modules/" \;
        echo "    $(find "${AK3_WORK_DIR}/modules" -name '*.ko' | wc -l) modules (no depmod index)"
    fi
fi

# Device check + flashable ZIP
cd "${AK3_WORK_DIR}"
ZIP_PATH="${OUTPUT_ZIP_DIR}/${ZIP_NAME}"
create_zip() {
    if command -v zip >/dev/null 2>&1; then
        zip -r9 "${ZIP_PATH}" \
            anykernel.sh Image.gz META-INF tools modules \
            -x '*.git*' '*placeholder*' >/dev/null && return 0
    fi
    # Fallback for environments where the zip binary is missing or
    # gets OOM-killed; python3 is part of the build dependencies anyway.
    command -v python3 >/dev/null 2>&1 || return 1
    python3 - "${ZIP_PATH}" <<'PY'
import os, sys, zipfile
out = sys.argv[1]
entries = ["anykernel.sh", "Image.gz", "META-INF", "tools", "modules"]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
    for entry in entries:
        if os.path.isfile(entry):
            zf.write(entry, entry)
            continue
        for root, dirs, files in os.walk(entry):
            dirs.sort()
            zf.write(root, os.path.relpath(root, ".") + "/")
            for f in sorted(files):
                if f.endswith(".git") or "placeholder" in f:
                    continue
                p = os.path.join(root, f)
                zf.write(p, os.path.relpath(p, "."))
PY
}

if ! create_zip; then
    echo "[!] Error: creating ${ZIP_NAME} failed"
    rm -f "${ZIP_PATH}"
    exit 1
fi
[ -s "${ZIP_PATH}" ] || {
    echo "[!] Error: ${ZIP_NAME} is empty"
    rm -f "${ZIP_PATH}"
    exit 1
}

echo "=========================================="
echo "[✓] Flashable AnyKernel3 zip created:"
echo "    -> ${OUTPUT_ZIP_DIR}/${ZIP_NAME}"
echo "=========================================="

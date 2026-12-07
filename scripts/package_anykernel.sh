#!/usr/bin/env bash
# ========================================================
# Kali NetHunter AnyKernel3 Packager for SM-A325F
# ========================================================

set -euo pipefail

KERNEL_DIR="${1:-$(pwd)/kernel}"
OUT_DIR="${2:-$(pwd)/out}"
OUTPUT_ZIP_DIR="${3:-$(pwd)/releases}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AK3_TEMPLATE_DIR="${SCRIPT_DIR}/../anykernel3"
AK3_WORK_DIR="$(mktemp -d -t ak3_a325f_XXXXXX)"

DATE_TAG=$(date +"%Y%m%d_%H%M")
ZIP_NAME="NetHunter-Kernel-A325F-${DATE_TAG}.zip"

mkdir -p "${OUTPUT_ZIP_DIR}"

echo "=========================================="
echo "Preparing AnyKernel3 package..."
echo "=========================================="

# Clone latest AnyKernel3 base if not cached
git clone --depth=1 https://github.com/osm0sis/AnyKernel3.git "${AK3_WORK_DIR}"

# Overlay our custom A325F anykernel.sh
cp "${AK3_TEMPLATE_DIR}/anykernel.sh" "${AK3_WORK_DIR}/anykernel.sh"

# Copy kernel image (Image.gz-dtb or Image.gz)
IMAGE_FOUND=false
for img in "${OUT_DIR}/arch/arm64/boot/Image.gz-dtb" \
           "${OUT_DIR}/arch/arm64/boot/Image.gz" \
           "${OUT_DIR}/arch/arm64/boot/Image" \
           "${KERNEL_DIR}/arch/arm64/boot/Image.gz-dtb" \
           "${KERNEL_DIR}/arch/arm64/boot/Image.gz" \
           "${KERNEL_DIR}/arch/arm64/boot/Image"; do
    if [ -f "$img" ]; then
        echo "[+] Found kernel binary: $img"
        cp "$img" "${AK3_WORK_DIR}/Image.gz"
        IMAGE_FOUND=true
        break
    fi
done

if [ "$IMAGE_FOUND" = false ]; then
    echo "[!] Error: No kernel image found in out or kernel directory!"
    exit 1
fi

# Copy external WiFi modules if compiled
MODULES_DIR="${OUT_DIR}/modules_install"
if [ -d "${MODULES_DIR}" ]; then
    echo "[+] Packing compiled WiFi/NetHunter kernel modules..."
    mkdir -p "${AK3_WORK_DIR}/modules"
    find "${MODULES_DIR}" -name "*.ko" -exec cp {} "${AK3_WORK_DIR}/modules/" \;
fi

# Create flashable ZIP
cd "${AK3_WORK_DIR}"
zip -r9 "${OUTPUT_ZIP_DIR}/${ZIP_NAME}" * -x .git .gitignore README.md *placeholder

echo "=========================================="
echo "[✓] Flashable AnyKernel3 zip created:"
echo "    -> ${OUTPUT_ZIP_DIR}/${ZIP_NAME}"
echo "=========================================="

# Clean up temporary dir
rm -rf "${AK3_WORK_DIR}"

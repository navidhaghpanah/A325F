#!/usr/bin/env bash
# ========================================================
# Kali NetHunter Defconfig Merger
# Merges device defconfig with NetHunter & KernelSU fragments
# ========================================================

set -euo pipefail

KERNEL_DIR="${1:-$(pwd)/kernel}"
DEFCONFIG_NAME="${2:-a32_eur_open_defconfig}"
ENABLE_KSU="${3:-true}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${SCRIPT_DIR}/../configs"

TARGET_DEFCONFIG="${KERNEL_DIR}/arch/arm64/configs/${DEFCONFIG_NAME}"

if [ ! -f "${TARGET_DEFCONFIG}" ]; then
    echo "[!] Searching for alternative defconfig for MT6768/MT6769..."
    FOUND_CONFIG=$(find "${KERNEL_DIR}/arch/arm64/configs" -name "*a32*" -o -name "*mt6769*" -o -name "*mt6768*" | head -n 1 || true)
    if [ -n "${FOUND_CONFIG}" ]; then
        echo "[+] Found base defconfig: ${FOUND_CONFIG}"
        TARGET_DEFCONFIG="${FOUND_CONFIG}"
    else
        echo "[!] Error: No suitable base defconfig found in ${KERNEL_DIR}/arch/arm64/configs"
        exit 1
    fi
fi

echo "=========================================="
echo "Appending NetHunter configs to: $(basename "${TARGET_DEFCONFIG}")"
echo "=========================================="

# Create backup
cp "${TARGET_DEFCONFIG}" "${TARGET_DEFCONFIG}.bak"

# Append NetHunter fragment
cat "${CONFIG_DIR}/nethunter.config" >> "${TARGET_DEFCONFIG}"

# Append KernelSU fragment if requested
if [ "${ENABLE_KSU}" = "true" ] && [ -f "${CONFIG_DIR}/ksu.config" ]; then
    echo "[+] Appending KernelSU configs..."
    cat "${CONFIG_DIR}/ksu.config" >> "${TARGET_DEFCONFIG}"
fi

echo "[✓] Defconfig merged successfully!"

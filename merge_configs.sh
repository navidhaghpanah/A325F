#!/usr/bin/env bash
# ========================================================
# Kali NetHunter Defconfig Merger
#
# Takes the stock A32 defconfig, applies our NetHunter
# fragment with the kernel's own merge_config.sh (which
# honours Kconfig dependencies) and finally runs
# `make olddefconfig` so the result is a real, consistent
# .config instead of a text file with symbols appended.
# ========================================================

set -euo pipefail

KERNEL_DIR="${1:-$(pwd)/kernel}"
DEFCONFIG_NAME="${2:-a32_defconfig}"
ENABLE_KSU="${3:-true}"
OUT_DIR="${4:-}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${SCRIPT_DIR}/../configs"
ARCH="${ARCH:-arm64}"

TARGET_DEFCONFIG="${KERNEL_DIR}/arch/${ARCH}/configs/${DEFCONFIG_NAME}"

if [ ! -f "${TARGET_DEFCONFIG}" ]; then
    echo "[!] ${DEFCONFIG_NAME} not found, searching for an A32/MT6769 defconfig..."
    FOUND_CONFIG="$(find "${KERNEL_DIR}/arch/${ARCH}/configs" \
        \( -name "*a32*" -o -name "*mt6769*" -o -name "*mt6768*" \) 2>/dev/null | head -n 1 || true)"
    if [ -n "${FOUND_CONFIG}" ]; then
        TARGET_DEFCONFIG="${FOUND_CONFIG}"
        echo "[+] Using ${TARGET_DEFCONFIG}"
    else
        echo "[!] Error: no suitable base defconfig found"
        exit 1
    fi
fi

echo "=========================================="
echo "Base defconfig: ${TARGET_DEFCONFIG}"
echo "=========================================="

# Build the fragments. The base defconfig is NEVER modified.
FRAGMENTS=("${CONFIG_DIR}/nethunter.config")

if [ "${ENABLE_KSU}" = "true" ]; then
    # CONFIG_KSU only exists once KernelSU's setup patched
    # drivers/{,kernelsu/}Kconfig. Guard against corrupting the config.
    if grep -rqs "^config KSU\$" "${KERNEL_DIR}/drivers/Kconfig" \
            "${KERNEL_DIR}/drivers/kernelsu/Kconfig" 2>/dev/null; then
        echo "[+] KernelSU source detected, merging configs/ksu.config"
        FRAGMENTS+=("${CONFIG_DIR}/ksu.config")
    else
        echo "[!] KernelSU source not found in the kernel tree - skipping ksu.config"
    fi
fi

MAKE_ARGS=(ARCH="${ARCH}")
if [ -n "${OUT_DIR}" ]; then
    mkdir -p "${OUT_DIR}"
    MAKE_ARGS+=("O=${OUT_DIR}")
fi

# The tree's own merge script applies fragments with Kconfig
# dependency resolution (alldefconfig) - the old "cat >> defconfig"
# approach silently produced invalid configurations.
KCONFIG_CONFIG="${OUT_DIR:-${KERNEL_DIR}}/.config" \
    "${KERNEL_DIR}/scripts/kconfig/merge_config.sh" \
        -m \
        "${TARGET_DEFCONFIG}" \
        "${FRAGMENTS[@]}" 2>&1 | grep -vE "^\s*$|warning: (ignoring|config symbol|the type)" || true

echo "[-] Running olddefconfig to finalise dependencies..."
make -C "${KERNEL_DIR}" ${MAKE_ARGS[@]+"${MAKE_ARGS[@]}"} olddefconfig

CONFIG_FILE="${OUT_DIR:-${KERNEL_DIR}}/.config"
for sym in MAC80211 CFG80211 USB_CONFIGFS_F_HID TUN; do
    if grep -q "^CONFIG_${sym}=" "${CONFIG_FILE}"; then
        echo "    [✓] CONFIG_${sym}"
    else
        echo "    [x] CONFIG_${sym} missing!"
        exit 1
    fi
done

echo "=========================================="
echo "[✓] Configuration merged and finalised: ${CONFIG_FILE}"
echo "=========================================="

#!/usr/bin/env bash
# ==============================================================================
# Kali NetHunter Kernel Build Script for Samsung Galaxy A32 4G (SM-A325F)
# SoC: MediaTek Helio G80 (MT6769V) | Architecture: arm64
# ==============================================================================

set -euo pipefail

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KERNEL_DIR="${BASE_DIR}/kernel"
TOOLCHAIN_DIR="${BASE_DIR}/toolchains"
OUT_DIR="${BASE_DIR}/out"
RELEASE_DIR="${BASE_DIR}/releases"
LOG_FILE="${BASE_DIR}/build.log"

DEFCONFIG="${DEFCONFIG:-a32_defconfig}"
ENABLE_KSU="${ENABLE_KSU:-true}"
ENABLE_PATCHES="${ENABLE_PATCHES:-true}"

: > "${LOG_FILE}"

echo "=========================================================="
echo " Starting NetHunter Kernel Build for SM-A325F             "
echo " Date: $(date)                                            "
echo "=========================================================="

# 1. Toolchains
CLANG_PATH="${TOOLCHAIN_DIR}/clang/bin"
GCC64_PATH="${TOOLCHAIN_DIR}/gcc64/bin"
GCC32_PATH="${TOOLCHAIN_DIR}/gcc32/bin"

if [ ! -d "${CLANG_PATH}" ] || [ ! -d "${GCC64_PATH}" ]; then
    echo "[!] Toolchains not found. Running setup_environment.sh..."
    bash "${BASE_DIR}/scripts/setup_environment.sh"
fi

export PATH="${CLANG_PATH}:${GCC64_PATH}:${GCC32_PATH}:${PATH}"
export ARCH=arm64
export SUBARCH=arm64
export CC=clang
export CLANG_TRIPLE=aarch64-linux-gnu-
export CROSS_COMPILE=aarch64-linux-androidkernel-
export CROSS_COMPILE_ARM32=arm-linux-androideabi-
export KCFLAGS="-w"
export CONFIG_SECTION_MISMATCH_WARN_ONLY=y

# 2. Kernel source
if [ ! -d "${KERNEL_DIR}" ]; then
    cat <<EOF
==========================================================
[!] Kernel source not found at ${KERNEL_DIR}

Get the official Samsung source from https://opensource.samsung.com
(search SM-A325F, extract into 'kernel/'), or clone a maintained tree:

  git clone --depth=1 -b stock/A325FXXSADXG1 \\
      https://github.com/realahnet/android_kernel_samsung_a32 ${KERNEL_DIR}
==========================================================
EOF
    exit 1
fi

# 3. NetHunter patches (hard fail on conflicts)
if [ "${ENABLE_PATCHES}" = "true" ]; then
    bash "${BASE_DIR}/scripts/apply_patches.sh" "${KERNEL_DIR}"
fi

# 4. KernelSU (optional, non-fatal)
if [ "${ENABLE_KSU}" = "true" ]; then
    bash "${BASE_DIR}/scripts/setup_kernelsu.sh" "${KERNEL_DIR}" \
        || { echo "[!] KernelSU integration failed - continuing without it";
             ENABLE_KSU=false; }
fi

# 5. Defconfig + NetHunter fragment
mkdir -p "${OUT_DIR}"
bash "${BASE_DIR}/scripts/merge_configs.sh" "${KERNEL_DIR}" "${DEFCONFIG}" "${ENABLE_KSU}" "${OUT_DIR}"

# 5b. KernelSU patches seven kernel files while its Kbuild is parsed.
# Do that now, before the compiler runs, or fs/ and security/ objects get
# built from unpatched sources and the link fails.
if [ "${ENABLE_KSU}" = "true" ] && [ -e "${KERNEL_DIR}/drivers/kernelsu/Kbuild" ]; then
    bash "${BASE_DIR}/scripts/apply_ksu_backports.sh" "${KERNEL_DIR}" "${OUT_DIR}"
fi

# 6. Compile
echo "=========================================================="
echo "Compiling kernel image (jobs: $(nproc))..."
echo "=========================================================="
make -C "${KERNEL_DIR}" O="${OUT_DIR}" -j"$(nproc)" Image.gz 2>&1 | tee -a "${LOG_FILE}"

echo "[-] Compiling modules..."
make -C "${KERNEL_DIR}" O="${OUT_DIR}" -j"$(nproc)" modules 2>&1 | tee -a "${LOG_FILE}"
make -C "${KERNEL_DIR}" O="${OUT_DIR}" ARCH=arm64 \
    INSTALL_MOD_PATH="${OUT_DIR}/modules_install" modules_install 2>&1 | tee -a "${LOG_FILE}"

# 7. Package
echo "=========================================================="
echo "Packaging AnyKernel3 flashable ZIP..."
echo "=========================================================="
bash "${BASE_DIR}/scripts/package_anykernel.sh" "${KERNEL_DIR}" "${OUT_DIR}" "${RELEASE_DIR}"

echo "=========================================================="
echo "[✓] Build completed - see ${RELEASE_DIR}"
echo "=========================================================="

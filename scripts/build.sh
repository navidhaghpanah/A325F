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

DEFCONFIG="${DEFCONFIG:-a32_eur_open_defconfig}"
ENABLE_KSU="${ENABLE_KSU:-true}"
ENABLE_PATCHES="${ENABLE_PATCHES:-true}"

echo "=========================================================="
echo " Starting NetHunter Kernel Build for SM-A325F             "
echo " Date: $(date)                                            "
echo "=========================================================="

# 1. Check Toolchain
CLANG_PATH="${TOOLCHAIN_DIR}/clang/bin"
GCC64_PATH="${TOOLCHAIN_DIR}/gcc64/bin"
GCC32_PATH="${TOOLCHAIN_DIR}/gcc32/bin"

if [ ! -d "${CLANG_PATH}" ] || [ ! -d "${GCC64_PATH}" ]; then
    echo "[!] Toolchains not found. Running setup_environment.sh..."
    bash "${BASE_DIR}/scripts/setup_environment.sh"
fi

export PATH="${CLANG_PATH}:${GCC64_PATH}:${GCC32_PATH}:${PATH}"

# Compiler Flags & Environment
export ARCH=arm64
export SUBARCH=arm64
export CC=clang
export CLANG_TRIPLE=aarch64-linux-gnu-
export CROSS_COMPILE=aarch64-linux-android-
export CROSS_COMPILE_ARM32=arm-linux-androideabi-

# 2. Check Kernel Directory
if [ ! -d "${KERNEL_DIR}" ]; then
    echo "=========================================================="
    echo "[!] Official Samsung Kernel source folder not found at:"
    echo "    ${KERNEL_DIR}"
    echo " "
    echo "To get the official Samsung kernel source:"
    echo "1. Visit https://opensource.samsung.com"
    echo "2. Search for 'SM-A325F'"
    echo "3. Download the latest source package (e.g. SM-A325F_EUR_...zip)"
    echo "4. Extract the kernel tarball into '${KERNEL_DIR}'"
    echo " "
    echo "Alternative: Clone an existing maintained A325F tree:"
    echo "git clone --depth=1 https://github.com/realahnet/android_kernel_samsung_a32 ${KERNEL_DIR}"
    echo "=========================================================="
    exit 1
fi

cd "${KERNEL_DIR}"

# 3. Apply NetHunter Patches if requested
if [ "${ENABLE_PATCHES}" = "true" ]; then
    bash "${BASE_DIR}/scripts/apply_patches.sh" "${KERNEL_DIR}"
fi

# 4. Integrate KernelSU if requested
if [ "${ENABLE_KSU}" = "true" ] && [ ! -d "${KERNEL_DIR}/KernelSU" ] && [ ! -d "${KERNEL_DIR}/drivers/kernelsu" ]; then
    echo "[-] Integrating KernelSU Next..."
    curl -LSs "https://raw.githubusercontent.com/KernelSU-Next/KernelSU-Next/next/kernel/setup.sh" | bash - || true
fi

# 5. Merge Kali NetHunter Defconfig
bash "${BASE_DIR}/scripts/merge_configs.sh" "${KERNEL_DIR}" "${DEFCONFIG}" "${ENABLE_KSU}"

# 6. Build Kernel
echo "=========================================================="
echo "Compiling Kernel (Jobs: $(nproc))..."
echo "=========================================================="

mkdir -p "${OUT_DIR}"

make -C "${KERNEL_DIR}" O="${OUT_DIR}" "${DEFCONFIG}"
make -C "${KERNEL_DIR}" O="${OUT_DIR}" -j"$(nproc)" \
    Image.gz-dtb 2>&1 | tee "${BASE_DIR}/build.log" || \
make -C "${KERNEL_DIR}" O="${OUT_DIR}" -j"$(nproc)" \
    Image.gz 2>&1 | tee -a "${BASE_DIR}/build.log" || \
make -C "${KERNEL_DIR}" O="${OUT_DIR}" -j"$(nproc)" \
    Image 2>&1 | tee -a "${BASE_DIR}/build.log"

# Compile Modules
echo "[-] Compiling external Wi-Fi / NetHunter modules..."
make -C "${KERNEL_DIR}" O="${OUT_DIR}" -j"$(nproc)" modules || true
make -C "${KERNEL_DIR}" O="${OUT_DIR}" INSTALL_MOD_PATH="${OUT_DIR}/modules_install" modules_install || true

# 7. Package into AnyKernel3 Zip
echo "=========================================================="
echo "Packaging AnyKernel3 Flashable ZIP..."
echo "=========================================================="
bash "${BASE_DIR}/scripts/package_anykernel.sh" "${KERNEL_DIR}" "${OUT_DIR}" "${RELEASE_DIR}"

echo "=========================================================="
echo "[✓] Build Process Completed Successfully!"
echo "=========================================================="

#!/usr/bin/env bash
# ========================================================
# Kali NetHunter Toolchain & Build Environment Setup
# Target: Samsung Galaxy A32 4G (SM-A325F / MT6769)
# ========================================================

set -euo pipefail

TOOLCHAIN_DIR="$(pwd)/toolchains"
mkdir -p "${TOOLCHAIN_DIR}"

echo "=========================================="
echo "Installing Debian/Ubuntu build dependencies..."
echo "=========================================="
sudo apt-get update -y
sudo apt-get install -y \
    build-essential \
    bc \
    bison \
    flex \
    libssl-dev \
    libelf-dev \
    git \
    wget \
    curl \
    python3 \
    python-is-python3 \
    zip \
    unzip \
    tar \
    cpio \
    device-tree-compiler \
    lz4 \
    ccache

echo "=========================================="
echo "Downloading Toolchains (AOSP Clang & GCC)..."
echo "=========================================="

# 1. AOSP Clang (clang-r383902 or clang-r353983c standard for 4.14 Android kernels)
CLANG_DIR="${TOOLCHAIN_DIR}/clang"
if [ ! -d "${CLANG_DIR}" ]; then
    echo "[-] Cloning AOSP Clang (r383902)..."
    git clone --depth=1 https://gitlab.com/c3eru/android_prebuilts_clang_host_linux-x86_clang-r383902.git "${CLANG_DIR}"
else
    echo "[+] Clang already exists at ${CLANG_DIR}"
fi

# 2. GCC 64-bit Cross Compiler (aarch64-linux-android-4.9)
GCC64_DIR="${TOOLCHAIN_DIR}/gcc64"
if [ ! -d "${GCC64_DIR}" ]; then
    echo "[-] Cloning GCC 64-bit cross-compiler..."
    git clone --depth=1 https://android.googlesource.com/platform/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9 "${GCC64_DIR}"
else
    echo "[+] GCC 64-bit already exists at ${GCC64_DIR}"
fi

# 3. GCC 32-bit Cross Compiler (arm-linux-androideabi-4.9)
GCC32_DIR="${TOOLCHAIN_DIR}/gcc32"
if [ ! -d "${GCC32_DIR}" ]; then
    echo "[-] Cloning GCC 32-bit cross-compiler..."
    git clone --depth=1 https://android.googlesource.com/platform/prebuilts/gcc/linux-x86/arm/arm-linux-androideabi-4.9 "${GCC32_DIR}"
else
    echo "[+] GCC 32-bit already exists at ${GCC32_DIR}"
fi

echo "=========================================="
echo "[✓] Environment setup completed successfully!"
echo "=========================================="

#!/usr/bin/env bash
# ========================================================
# Kali NetHunter Toolchain & Build Environment Setup
# Target: Samsung Galaxy A32 4G (SM-A325F / MT6769)
# ========================================================

set -euo pipefail

TOOLCHAIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/toolchains"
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
    ccache \
    patch

echo "=========================================="
echo "Downloading toolchains (AOSP Clang & GCC 4.9)..."
echo "=========================================="

# AOSP Clang r383902 - the exact version this 4.14 MTK kernel is built with.
# (The old gitlab.com/c3eru mirror is unreliable; use the GitHub mirror.)
CLANG_DIR="${TOOLCHAIN_DIR}/clang"
if [ ! -d "${CLANG_DIR}" ]; then
    echo "[-] Cloning AOSP Clang r383902..."
    git clone --depth=1 -b 10 \
        https://github.com/AOSP-10/prebuilts_clang_host_linux-x86_clang-r383902.git \
        "${CLANG_DIR}"
else
    echo "[+] Clang already present at ${CLANG_DIR}"
fi

# GCC 4.9 cross toolchains (arm64 + arm32), from the LineageOS mirrors
GCC64_DIR="${TOOLCHAIN_DIR}/gcc64"
if [ ! -d "${GCC64_DIR}" ]; then
    echo "[-] Cloning GCC 64-bit cross-compiler..."
    git clone --depth=1 -b lineage-19.1 \
        https://github.com/LineageOS/android_prebuilts_gcc_linux-x86_aarch64_aarch64-linux-android-4.9.git \
        "${GCC64_DIR}"
else
    echo "[+] GCC 64-bit already present at ${GCC64_DIR}"
fi

GCC32_DIR="${TOOLCHAIN_DIR}/gcc32"
if [ ! -d "${GCC32_DIR}" ]; then
    echo "[-] Cloning GCC 32-bit cross-compiler..."
    git clone --depth=1 -b lineage-19.1 \
        https://github.com/LineageOS/android_prebuilts_gcc_linux-x86_arm_arm-linux-androideabi-4.9.git \
        "${GCC32_DIR}"
else
    echo "[+] GCC 32-bit already present at ${GCC32_DIR}"
fi

echo "=========================================="
echo "[✓] Environment setup completed successfully!"
echo "=========================================="

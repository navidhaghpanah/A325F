#!/usr/bin/env bash
# ========================================================
# Apply KernelSU's in-tree backports BEFORE compiling
#
# KernelSU's Kbuild is not a normal Kbuild. While being parsed it
# sed-patches seven kernel source files to add backports that 4.14
# lacks:
#
#   fs/namespace.c                     can_umount(), path_umount()
#   fs/internal.h                      path_umount() prototype
#   include/linux/seccomp.h            atomic_t filter_count
#   security/selinux/hooks.c           selinux_inode()/selinux_cred()
#   security/selinux/selinuxfs.c       selinux_inode()
#   security/selinux/xfrm.c            selinux_cred()
#   security/selinux/include/objsec.h  selinux_inode(), selinux_cred()
#
# Those $(shell sed ...) lines only run when drivers/kernelsu/Kbuild is
# actually parsed. On a clean tree with `make -j Image.gz`, fs/ and
# security/ are compiled long before drivers/, so their objects are built
# from UNPATCHED sources and the link fails. Measured locally:
#
#   fs/namespace.o   compiled  00:41:59
#   namespace.c      patched   00:46:43   <- 4m44s too late
#
# That is why every CI run died with a different symptom:
# `undefined reference to path_umount`, then missing selinux helpers, ...
#
# Fix: parse drivers/kernelsu/ once, deliberately, after .config exists
# and before the real build starts. That runs every $(shell sed ...) in
# KSU's Kbuild while nothing has been compiled yet, so the subsequent
# `make Image.gz` sees fully patched sources.
#
# This must run AFTER the defconfig is merged: without a .config, make
# stops in silentoldconfig and never reaches drivers/, so KSU's Kbuild is
# never parsed and nothing gets patched.
# ========================================================

set -euo pipefail

KERNEL_DIR="${1:-$(pwd)/kernel}"
OUT_DIR="${2:-$(dirname "${KERNEL_DIR}")/out}"

KERNEL_DIR="$(cd "${KERNEL_DIR}" && pwd)"

# sym:file pairs that must be present once KSU's Kbuild has run
KSU_BACKPORTS="path_umount:fs/namespace.c path_umount:fs/internal.h \
filter_count:include/linux/seccomp.h selinux_inode:security/selinux/hooks.c \
selinux_inode:security/selinux/selinuxfs.c selinux_cred:security/selinux/xfrm.c \
selinux_cred:security/selinux/include/objsec.h"

cd "${KERNEL_DIR}"

# Nothing to do when KernelSU is not in the tree.
if [ ! -e drivers/kernelsu/Kbuild ]; then
    echo "[-] KernelSU not present - no backports needed"
    exit 0
fi

# `make drivers/kernelsu/` has to get past kbuild's `prepare` stage before
# it descends into drivers/, and prepare compiles with the target compiler.
# Callers that already set CC/CROSS_COMPILE (build.sh, the compile step)
# win. Otherwise look for the toolchains CI checks out next to the kernel
# and adopt them, so this step behaves the same in every caller.
if [ -z "${CC:-}" ]; then
    for root in "${GITHUB_WORKSPACE:-}" "$(dirname "${KERNEL_DIR}")" "$(pwd)/.."; do
        [ -n "${root}" ] || continue
        if [ -x "${root}/toolchains/clang/bin/clang" ]; then
            export PATH="${root}/toolchains/clang/bin:${root}/toolchains/gcc64/bin:${root}/toolchains/gcc32/bin:${PATH}"
            export CC=clang
            export CLANG_TRIPLE=aarch64-linux-gnu-
            export CROSS_COMPILE=aarch64-linux-androidkernel-
            export CROSS_COMPILE_ARM32=arm-linux-androideabi-
            echo "[-] Using toolchains from ${root}/toolchains"
            break
        fi
    done
fi

all_present() {
    local entry sym file
    for entry in ${KSU_BACKPORTS}; do
        sym="${entry%%:*}"; file="${entry#*:}"
        grep -q "${sym}" "${file}" 2>/dev/null || return 1
    done
    return 0
}

echo "=========================================="
echo " Applying KernelSU in-tree backports"
echo "=========================================="

if all_present; then
    echo "[-] All 7 backports already applied"
else
    if [ ! -f "${OUT_DIR}/.config" ]; then
        echo "[x] ${OUT_DIR}/.config missing - run merge_configs.sh first"
        exit 1
    fi

    # Parsing drivers/kernelsu/ triggers every $(shell sed ...) in its
    # Kbuild. Compile errors here are expected and irrelevant (KSU objects
    # may not build yet); only the side effect on the sources matters.
    make -C "${KERNEL_DIR}" O="${OUT_DIR}" ARCH="${ARCH:-arm64}" \
        ${CC:+CC=${CC}} ${CLANG_TRIPLE:+CLANG_TRIPLE=${CLANG_TRIPLE}} \
        ${CROSS_COMPILE:+CROSS_COMPILE=${CROSS_COMPILE}} \
        ${CROSS_COMPILE_ARM32:+CROSS_COMPILE_ARM32=${CROSS_COMPILE_ARM32}} \
        ${HOSTCC:+HOSTCC=${HOSTCC}} \
        drivers/kernelsu/ >/dev/null 2>&1 || true
fi

missing=0
for entry in ${KSU_BACKPORTS}; do
    sym="${entry%%:*}"; file="${entry#*:}"
    if grep -q "${sym}" "${file}" 2>/dev/null; then
        echo "    [✓] ${sym} in ${file}"
    else
        echo "    [x] ${sym} MISSING from ${file}"
        missing=1
    fi
done

if [ "${missing}" -ne 0 ]; then
    cat <<'EOF'
[x] KernelSU's backports did not apply. The build would fail to link.

    The usual cause is that drivers/kernelsu/Kbuild was not parsed -
    i.e. CONFIG_KSU is not enabled in .config, or the driver is not
    wired into drivers/Makefile. Check that merge_configs.sh reported
    "[✓] CONFIG_KSU".
EOF
    exit 1
fi

echo "=========================================="
echo "[✓] All KernelSU backports applied"
echo "=========================================="

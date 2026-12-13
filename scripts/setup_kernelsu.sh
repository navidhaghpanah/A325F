#!/usr/bin/env bash
# ========================================================
# KernelSU-Next integration for non-GKI Samsung A32 (4.14)
#
# The old workflow did:
#   curl .../KernelSU-Next/next/kernel/setup.sh | bash
# That branch and that path do not exist (the setup script lives at
# <repo>/kernel/setup.sh on the `dev` branch), the pipeline swallowed
# the failure with `|| true`, and the KSU fragment was merged anyway.
#
# This script does it explicitly, verifies every step and exits
# non-zero when KernelSU cannot be integrated, so the caller can
# decide to build without root support instead of failing silently.
# ========================================================

set -euo pipefail

KERNEL_DIR="${1:-$(pwd)/kernel}"
KSU_BRANCH="${KSU_BRANCH:-dev}"
KSU_TAG="${KSU_TAG:-}"   # empty = latest tag on that branch

cd "${KERNEL_DIR}"

if [ -d drivers/kernelsu ] || [ -e drivers/kernelsu ]; then
    echo "[+] KernelSU already present in the tree"
    exit 0
fi

echo "[-] Cloning KernelSU-Next (${KSU_BRANCH})..."
git clone --depth=1 -b "${KSU_BRANCH}" \
    https://github.com/KernelSU-Next/KernelSU-Next.git KernelSU

if [ -n "${KSU_TAG}" ]; then
    git -C KernelSU fetch --depth=1 origin "${KSU_TAG}"
    git -C KernelSU checkout -q "${KSU_TAG}"
fi

echo "[-] Linking KernelSU into the kernel tree..."
# Upstream setup.sh handles both GKI (common/drivers) and non-GKI (drivers)
# layouts; it must be executed from the kernel root.
if [ -f KernelSU/kernel/setup.sh ]; then
    ( cd "${KERNEL_DIR}" && sh KernelSU/kernel/setup.sh ) || {
        echo "[!] setup.sh failed; falling back to manual integration"
    }
fi

if [ ! -e drivers/kernelsu ]; then
    echo "[-] Manual integration (symlink + Makefile/Kconfig hooks)"
    ln -sf "$(realpath --relative-to=drivers KernelSU/kernel)" drivers/kernelsu

    grep -q "kernelsu" drivers/Makefile 2>/dev/null || \
        echo 'obj-$(CONFIG_KSU) += kernelsu/' >> drivers/Makefile

    grep -q "drivers/kernelsu/Kconfig" drivers/Kconfig 2>/dev/null || \
        sed -i 's#^source "drivers/.*Kconfig"#&\nsource "drivers/kernelsu/Kconfig"#' drivers/Kconfig
fi

# Hard verification: Kconfig must expose CONFIG_KSU now
if ! grep -qs "^config KSU\$" drivers/Kconfig drivers/kernelsu/Kconfig; then
    echo "[x] CONFIG_KSU is still not defined - integration failed"
    exit 1
fi

if ! grep -qs "kernelsu" drivers/Makefile; then
    echo "[x] drivers/Makefile is missing the kernelsu hook - integration failed"
    exit 1
fi

# KernelSU needs kprobes on this non-GKI kernel
if ! grep -q "^config KPROBES\$" kernel/Kconfig 2>/dev/null && \
   ! grep -rqs "^config KPROBES\$" kernel/ 2>/dev/null; then
    echo "[!] Warning: CONFIG_KPROBES symbol not found in this kernel"
fi

echo "[✓] KernelSU-Next integrated"

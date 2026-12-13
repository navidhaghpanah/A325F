#!/usr/bin/env bash
# ========================================================
# Kali NetHunter Patch Applier
#
# Applies the NetHunter kernel patches to a Samsung A32 tree:
#   0001 - mac80211/cfg80211 monitor mode + raw frame injection
#   0002 - Realtek RTL8761B (UB500) support in btusb
#   0003 - ath9k_htc symbol naming conflict workaround
#
# IMPORTANT: a patch that does not apply is a hard error.
# The previous version printed "Skipped ..." and exited 0,
# which is how a build could "succeed" without any NetHunter
# functionality actually being present.
# ========================================================

set -euo pipefail

KERNEL_DIR="${1:-$(pwd)/kernel}"
PATCH_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../patches" && pwd)"

if [ ! -d "${KERNEL_DIR}" ]; then
    echo "[!] Error: Kernel directory '${KERNEL_DIR}' does not exist!"
    echo "Usage: $0 /path/to/kernel/source"
    exit 1
fi

# Patches touch drivers that are only built for arm64; refuse to
# silently apply against the wrong tree.
if [ ! -f "${KERNEL_DIR}/arch/arm64/configs/a32_defconfig" ]; then
    echo "[!] Warning: ${KERNEL_DIR} does not look like the A325F tree"
    echo "    (arch/arm64/configs/a32_defconfig missing); continuing anyway."
fi

echo "=========================================="
echo "Applying Kali NetHunter patches to: ${KERNEL_DIR}"
echo "=========================================="

cd "${KERNEL_DIR}"

# git apply needs a git repo; these trees can also be plain tarballs
GIT_PREFIX=""
if [ -d .git ]; then
    GIT_PREFIX="git -C ${KERNEL_DIR}"
fi

applied=0
for patch in "${PATCH_DIR}"/*.patch; do
    [ -f "$patch" ] || continue
    name="$(basename "$patch")"
    echo "[-] ${name}"

    if patch -p1 --dry-run --forward --silent < "$patch" >/dev/null 2>&1; then
        patch -p1 --forward --silent < "$patch"
        echo "    [+] Applied"
        applied=$((applied + 1))
    elif patch -p1 --dry-run --reverse --silent < "$patch" >/dev/null 2>&1; then
        # --reverse dry-run succeeding means it is already in the tree
        echo "    [+] Already applied, skipping"
        applied=$((applied + 1))
    else
        echo "    [x] ERROR: patch does not apply (conflicts with this kernel tree)"
        echo "        Re-generate the patch against this exact kernel source,"
        echo "        or remove it from patches/ and re-run."
        exit 1
    fi
done

if [ "$applied" -eq 0 ]; then
    echo "[!] Error: no patches found in ${PATCH_DIR}"
    exit 1
fi

# Sanity check: the injection patch must be visible in the tree
if ! grep -q "IEEE80211_TX_CTL_INJECTED" net/mac80211/tx.c 2>/dev/null; then
    echo "[!] Warning: injection marker not found in net/mac80211/tx.c"
    echo "    (the tree may already have an equivalent injection patch)"
fi

echo "=========================================="
echo "[✓] NetHunter patches applied (${applied})"
echo "=========================================="

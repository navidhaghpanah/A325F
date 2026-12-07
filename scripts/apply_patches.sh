#!/usr/bin/env bash
# ========================================================
# Kali NetHunter Patch Applier
# Applies injection, HID gadget, and SELinux patches to kernel tree
# ========================================================

set -euo pipefail

KERNEL_DIR="${1:-$(pwd)/kernel}"
PATCH_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../patches" && pwd)"

if [ ! -d "${KERNEL_DIR}" ]; then
    echo "[!] Error: Kernel directory '${KERNEL_DIR}' does not exist!"
    echo "Usage: $0 /path/to/kernel/source"
    exit 1
fi

echo "=========================================="
echo "Applying Kali NetHunter Patches to: ${KERNEL_DIR}"
echo "=========================================="

cd "${KERNEL_DIR}"

for patch in "${PATCH_DIR}"/*.patch; do
    if [ -f "$patch" ]; then
        echo "[-] Applying $(basename "$patch")..."
        if git apply --check "$patch" 2>/dev/null; then
            git apply "$patch"
            echo "    [+] Successfully applied $(basename "$patch")"
        else
            echo "    [!] Patch does not apply cleanly with git apply, attempting 3-way or dry-run..."
            patch -p1 --dry-run < "$patch" && patch -p1 < "$patch" || echo "    [!] Skipped $(basename "$patch") (may already be applied or conflict)"
        fi
    fi
done

echo "=========================================="
echo "[✓] NetHunter patches applied!"
echo "=========================================="

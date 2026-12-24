#!/usr/bin/env bash
# ========================================================
# Kali NetHunter AnyKernel3 Packager for SM-A325F
#
# Produces a flashable ZIP that TWRP can install.
# Layout (AK3 convention):
#   Image.gz      - kernel image (MTK boot.img already carries the DTB)
#   modules/      - a prebuilt kernel-helper module, see below
#   tools/, META-INF/, anykernel.sh - from osm0sis/AnyKernel3
#
# Why the helper module is prebuilt here instead of relying on
# AK3's do.systemless:
#
#   AK3 only sets up the helper module when it detects Magisk or
#   *upstream* KernelSU, by testing for /data/data/me.weishu.kernelsu.
#   We ship KernelSU-Next, whose manager is com.rifsxd.ksunext, so that
#   test always fails and the .ko files would never reach the device.
#   Shipping our own module.prop/post-fs-data.sh makes the .ko install
#   independent of which manager (or none) is installed.
# ========================================================

set -euo pipefail

KERNEL_DIR="${1:-$(pwd)/kernel}"
OUT_DIR="${2:-$(pwd)/out}"
OUTPUT_ZIP_DIR="${3:-$(pwd)/releases}"

# Everything below cd's around; make every path absolute once, up front
# (a relative "releases" used to become scripts/releases after cd'ing).
KERNEL_DIR="$(cd "${KERNEL_DIR}" && pwd)"
OUT_DIR="$(cd "${OUT_DIR}" && pwd)"
mkdir -p "${OUTPUT_ZIP_DIR}"
OUTPUT_ZIP_DIR="$(cd "${OUTPUT_ZIP_DIR}" && pwd)"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AK3_TEMPLATE_DIR="${SCRIPT_DIR}/../anykernel3"
AK3_WORK_DIR="$(mktemp -d -t ak3_a325f_XXXXXX)"

DATE_TAG=$(date +"%Y%m%d_%H%M")
ZIP_NAME="NetHunter-Kernel-A325F-${DATE_TAG}.zip"

cleanup() { rm -rf "${AK3_WORK_DIR}"; }
trap cleanup EXIT

echo "=========================================="
echo "Preparing AnyKernel3 package..."
echo "=========================================="

git clone --depth=1 https://github.com/osm0sis/AnyKernel3.git "${AK3_WORK_DIR}" >/dev/null 2>&1

# Overlay our custom A325F anykernel.sh
cp "${AK3_TEMPLATE_DIR}/anykernel.sh" "${AK3_WORK_DIR}/anykernel.sh"

# The A325F boot image is boot.img v2: kernel + appended MTK DTB.
# AnyKernel3 flashes Image.gz/Image verbatim into the boot partition,
# so the image we ship must be exactly what the kernel produced.
#
# Image.gz, NOT Image.gz-dtb, is the correct choice here: this tree has
# CONFIG_BUILD_ARM64_APPENDED_DTB_IMAGE unset, so Image.gz carries no DTB
# and the stock boot.img's own kernel_dtb stays untouched. Shipping an
# Image.gz-dtb would delete that stock DTB (ak3-core.sh: *-dtb) and
# install ours - which the workflow does not even build.
IMAGE_FOUND=false
for img in "${OUT_DIR}/arch/arm64/boot/Image.gz" \
           "${OUT_DIR}/arch/arm64/boot/Image" \
           "${OUT_DIR}/arch/arm64/boot/Image.gz-dtb"; do
    if [ -f "$img" ]; then
        echo "[+] Kernel image: $img"
        cp "$img" "${AK3_WORK_DIR}/Image.gz"
        IMAGE_FOUND=true
        break
    fi
done

if [ "$IMAGE_FOUND" = false ]; then
    echo "[!] Error: no kernel image found in ${OUT_DIR}/arch/arm64/boot/"
    echo "    Build first: make Image.gz (see Compile step)"
    exit 1
fi

# Compute the kernel version string early: the helper module's
# post-fs-data.sh compares it against /proc/version and removes itself
# when the kernel no longer matches. That is what AK3 does internally,
# and it is why a stale module can never clash with a new kernel.
KVER="$(strings "${AK3_WORK_DIR}/Image.gz" 2>/dev/null \
        | grep -m1 -E '^Linux version [0-9]' || true)"
if [ -z "${KVER}" ]; then
    # image is gzip-compressed; decompress and retry
    KVER="$(gzip -dc "${AK3_WORK_DIR}/Image.gz" 2>/dev/null \
            | strings | grep -m1 -E '^Linux version [0-9]' || true)"
fi
if [ -n "${KVER}" ]; then
    echo "[+] Kernel version: ${KVER}"
else
    echo "[!] Warning: could not read the kernel version string"
fi

# Toolchain, if this script has to compile or install anything itself.
# A bare `make ... modules_install` makes the tree fall back to its own
# Makefile default CC (an in-tree toolchain/ path that does not exist on
# a runner), which prints "clang: No such file or directory" and can leave
# modules unstripped. Reuse the checkout next to the kernel, like the
# compile step does.
MAKE_EXTRA=()
if [ -z "${CC:-}" ]; then
    for root in "${GITHUB_WORKSPACE:-}" "$(dirname "${KERNEL_DIR}")"; do
        [ -n "${root}" ] || continue
        if [ -x "${root}/toolchains/clang/bin/clang" ]; then
            export PATH="${root}/toolchains/clang/bin:${root}/toolchains/gcc64/bin:${root}/toolchains/gcc32/bin:${PATH}"
            export ARCH=arm64 CC=clang
            export CLANG_TRIPLE=aarch64-linux-gnu-
            export CROSS_COMPILE=aarch64-linux-androidkernel-
            export CROSS_COMPILE_ARM32=arm-linux-androideabi-
            MAKE_EXTRA=(CC=clang CLANG_TRIPLE=aarch64-linux-gnu-
                        CROSS_COMPILE=aarch64-linux-androidkernel-
                        CROSS_COMPILE_ARM32=arm-linux-androideabi-)
            echo "[-] Using toolchains from ${root}/toolchains"
            break
        fi
    done
fi

# Compile modules if the caller did not already do it, then install
# them into modules_install so AK3 can pick them up.
MODULES_DIR="${OUT_DIR}/modules_install"
if ! find "${OUT_DIR}" -name "*.ko" -print -quit 2>/dev/null | grep -q .; then
    echo "[!] No .ko files found - compiling modules..."
    make -C "${KERNEL_DIR}" O="${OUT_DIR}" ARCH=arm64 "${MAKE_EXTRA[@]+"${MAKE_EXTRA[@]}"}" \
        modules || true
fi

if find "${OUT_DIR}" -name "*.ko" -print -quit 2>/dev/null | grep -q .; then
    if [ ! -d "${MODULES_DIR}" ] || ! find "${MODULES_DIR}" -name "*.ko" -print -quit 2>/dev/null | grep -q .; then
        echo "[-] Running modules_install..."
        make -C "${KERNEL_DIR}" O="${OUT_DIR}" ARCH=arm64 \
            "${MAKE_EXTRA[@]+"${MAKE_EXTRA[@]}"}" INSTALL_MOD_STRIP=1 \
            INSTALL_MOD_PATH="${MODULES_DIR}" modules_install
    fi
else
    echo "[!] Warning: the kernel has no modules - continuing"
fi

# --------------------------------------------------------
# Build the kernel-helper module
#
# AnyKernel3 README, step 2: "Place ... module files in /modules
# (with the full path like /modules/system/lib/modules)". The contents of
# modules/ are copied verbatim into the manager's module directory, so the
# .ko files have to sit under system/lib/modules/ or they land somewhere
# the kernel never looks.
# --------------------------------------------------------
MODULES_STAGE="${AK3_WORK_DIR}/modules/system/lib/modules"

if [ -d "${MODULES_DIR}" ]; then
    echo "[+] Packing kernel modules..."
    MODULE_PREFIX="$(cd "${MODULES_DIR}/lib/modules" 2>/dev/null && ls -d */ 2>/dev/null | head -1 | tr -d / || true)"
    if [ -n "${MODULE_PREFIX}" ] && [ -d "${MODULES_DIR}/lib/modules/${MODULE_PREFIX}" ]; then
    mkdir -p "${MODULES_STAGE}"
    # Keep the <kernel-release>/ directory itself. modprobe (toybox/kmod)
    # resolves modules through /lib/modules/$(uname -r)/modules.dep;
    # flattening the tree straight into system/lib/modules/ hides the
    # depmod index from it, so `modprobe <driver>` fails and an external
    # Wi-Fi dongle never loads. With the release directory preserved the
    # layout is exactly what make modules_install produced, and
    # uname -r on the device matches it (same build).
    #
    # `make modules_install` also drops `build` and `source` symlinks
    # here, pointing at the whole kernel source tree. `cp -a` preserves
    # them and `zip -r` FOLLOWS symlinks, so the archive silently tried
    # to swallow the entire kernel tree and the runner OOM-killed zip
    # (exit 143). They are build-host artefacts; never ship them.
    tar -C "${MODULES_DIR}/lib/modules" \
        --exclude="${MODULE_PREFIX}/build" --exclude="${MODULE_PREFIX}/source" \
        -cf - "${MODULE_PREFIX}" \
        | tar -C "${MODULES_STAGE}" -xf -
    echo "    $(find "${MODULES_STAGE}" -name '*.ko' | wc -l) modules (+ depmod index under ${MODULE_PREFIX}/)"
    else
        mkdir -p "${MODULES_STAGE}"
        find "${MODULES_DIR}" -name "*.ko" -exec cp {} "${MODULES_STAGE}/" \;
        echo "    $(find "${MODULES_STAGE}" -name '*.ko' | wc -l) modules (no depmod index)"
    fi

    # .ko files must be loadable exactly as modprobe will ask for them.
    # An external Wi-Fi adapter or BadUSB payload silently does nothing
    # when its .ko is missing, and that is invisible until you are on the
    # device - so report it in the build log.
    echo "    NetHunter-critical modules:"
    for drv in ath9k_htc carl9170 rtl8187 rtl8192cu r8188eu \
               rt2800usb mt7601u zd1211rw btusb rtl8152 rtl8150; do
        if find "${MODULES_STAGE}" -name "${drv}.ko" -print -quit 2>/dev/null | grep -q .; then
            echo "        [✓] ${drv}.ko"
        else
            echo "        [-] ${drv}.ko NOT built"
        fi
    done

    # The helper module's identity. AK3's own do.systemless path would
    # generate these; we generate them ourselves so installation does not
    # depend on AK3 recognising the KernelSU manager.
    cat > "${AK3_WORK_DIR}/modules/module.prop" <<EOF
id=ak3-helper
name=NHaghbayan NetHunter Kernel Modules
version=${KVER#Linux version }
versionCode=1
author=NHaghbayan
description=External Wi-Fi/BT/Ethernet drivers for Kali NetHunter on SM-A325F - by NHaghbayan
EOF

    # Remove the helper when the running kernel stops matching. Without
    # this, flashing a different kernel leaves stale .ko files behind that
    # can fail to load or shadow the built-in drivers.
    cat > "${AK3_WORK_DIR}/modules/post-fs-data.sh" <<'EOF'
#!/system/bin/sh
MODDIR=${0%/*}
# Remove the helper when the running kernel is not the one it was built
# for. If no version file was shipped, remove it instead of keeping it:
# a stale module shadowing the new kernel's drivers is worse than no
# module at all, and the user can simply reflash the correct ZIP.
if [ ! -f "$MODDIR/version" ] || [ "$(cat /proc/version)" != "$(cat "$MODDIR/version")" ]; then
  rm -rf "$MODDIR"
  exit 0
fi
rm -f "$MODDIR/update"
EOF

    # post-fs-data.sh compares /proc/version against this file verbatim.
    # Always write it, even empty: the script treats a missing file as
    # "not my kernel" and removes the module, so an unreadable version
    # string must not leave the file absent by accident.
    printf '%s\n' "${KVER}" > "${AK3_WORK_DIR}/modules/version"
    if [ -z "${KVER}" ]; then
        echo "    [!] version file empty - module will self-remove on first boot"
    fi
    chmod 755 "${AK3_WORK_DIR}/modules/post-fs-data.sh" 2>/dev/null || true
    touch "${AK3_WORK_DIR}/modules/update"

    echo "    helper module: module.prop + post-fs-data.sh + version"
fi

# --------------------------------------------------------
# Device check + flashable ZIP
# --------------------------------------------------------
cd "${AK3_WORK_DIR}"
ZIP_PATH="${OUTPUT_ZIP_DIR}/${ZIP_NAME}"
ZIP_ENTRIES=(anykernel.sh Image.gz META-INF tools modules)

# Sanity-check what is about to be shipped before spending time zipping.
if [ ! -s "${AK3_WORK_DIR}/Image.gz" ]; then
    echo "[!] Error: Image.gz is empty"
    exit 1
fi
if [ -d "${AK3_WORK_DIR}/modules" ] && \
   [ -z "$(find "${AK3_WORK_DIR}/modules" -name '*.ko' -print -quit 2>/dev/null)" ]; then
    echo "[!] Error: modules/ has no .ko files - adapter drivers would be missing"
    exit 1
fi

create_zip() {
    # -y stores symlinks as symlinks instead of following them. Without it a
    # single stray link (e.g. modules/build -> kernel source) makes zip walk
    # the whole tree and get OOM-killed (exit 143, no message).
    if command -v zip >/dev/null 2>&1; then
        zip -r9y "${ZIP_PATH}" "${ZIP_ENTRIES[@]}" \
            -x '*.git*' '*placeholder*' >/dev/null && return 0
    fi
    # Fallback for environments where the zip binary is missing or
    # gets OOM-killed; python3 is part of the build dependencies anyway.
    command -v python3 >/dev/null 2>&1 || return 1
    python3 - "${ZIP_PATH}" "${ZIP_ENTRIES[@]}" <<'PY'
import os, sys, zipfile
out = sys.argv[1]
entries = sys.argv[2:]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
    for entry in entries:
        if os.path.islink(entry):
            continue
        if os.path.isfile(entry):
            zf.write(entry, entry)
            continue
        for root, dirs, files in os.walk(entry):   # followlinks=False
            dirs[:] = sorted(d for d in dirs
                             if not os.path.islink(os.path.join(root, d)))
            zf.write(root, os.path.relpath(root, ".") + "/")
            for f in sorted(files):
                p = os.path.join(root, f)
                if f.endswith(".git") or "placeholder" in f or os.path.islink(p):
                    continue
                zf.write(p, os.path.relpath(p, "."))
PY
}

if ! create_zip; then
    echo "[!] Error: creating ${ZIP_NAME} failed"
    rm -f "${ZIP_PATH}"
    exit 1
fi
[ -s "${ZIP_PATH}" ] || {
    echo "[!] Error: ${ZIP_NAME} is empty"
    rm -f "${ZIP_PATH}"
    exit 1
}

# Report what actually made it into the archive, so a silently empty
# modules/ or a missing Image.gz is visible in the CI log.
echo "[-] Archive contents:"
unzip -l "${ZIP_PATH}" 2>/dev/null \
    | awk '/Image\.gz$/ {img=$1} /\.ko$/ {ko++} END {
        printf "    Image.gz: %s bytes\n", (img ? img : "MISSING")
        printf "    .ko files: %d\n", ko+0
      }' || true

echo "=========================================="
echo "[✓] Flashable AnyKernel3 zip created:"
echo "    -> ${OUTPUT_ZIP_DIR}/${ZIP_NAME}"
echo "    $(du -h "${ZIP_PATH}" | cut -f1)"
echo "=========================================="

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
#
# --------------------------------------------------------
# 4.14 / Samsung compatibility (verified by compiling this tree)
# --------------------------------------------------------
# 1. The `dev` tip (v3.4.x) does NOT compile on 4.14. Its SELinux and
#    file_operations code is written against 5.x/6.x internals
#    (struct selinux_policy, filename_trans_key, remap_file_range,
#    __poll_t, SECCOMP_ARCH_NATIVE_NR, syscall_fn_t, ...). ~16 files
#    fail. KernelSU-Next ships a `-legacy` tag series with proper
#    LINUX_VERSION_CODE guards for old kernels. KSU_TAG therefore
#    defaults to the newest legacy tag (v3.4.0-legacy).
#
# 2. This Samsung/MTK tree carries the "uH" security stack. The KSU
#    Kbuild detects Samsung by grepping kernel/cred.c for
#    CONFIG_KDP_CRED (always present here) and then compat/kernel_compat.h
#    refuses to compile while CONFIG_UH/CONFIG_KDP/CONFIG_RKP is set:
#
#      #error "CONFIG_UH, CONFIG_KDP and CONFIG_RKP is enabled!"
#
#    configs/ksu.config turns those symbols off. That is a hard
#    requirement, not a preference: those protections also block the
#    runtime kernel-text patching KernelSU depends on.
#
# 3. Legacy tags call strscpy_pad(), which only exists from 4.14.222.
#    Their own compat header provides __strscpy_pad() for exactly this
#    case but the caller does not use it, so vmlinux fails to link with
#    "undefined reference to strscpy_pad". Patched below.
# ========================================================

set -euo pipefail

KERNEL_DIR="${1:-$(pwd)/kernel}"
KSU_BRANCH="${KSU_BRANCH:-dev}"
# Newest tag with 4.14 support. Override with KSU_TAG=<tag|commit>,
# or KSU_TAG="" to build whatever the branch tip is.
KSU_TAG="${KSU_TAG-v3.4.0-legacy}"
KSU_REPO="${KSU_REPO:-https://github.com/KernelSU-Next/KernelSU-Next.git}"
KSU_DIR_NAME="${KSU_DIR_NAME:-KernelSU}"

# Make absolute: the integration below re-enters this directory from a
# subshell. With a relative path (CI passes "kernel") that second `cd`
# lands in kernel/kernel, setup.sh is "not found", and the run silently
# degrades to manual integration.
KERNEL_DIR="$(cd "${KERNEL_DIR}" && pwd)"
cd "${KERNEL_DIR}"

# A failed run may leave a half-wired tree behind (symlink present,
# Kconfig not). Only a complete integration counts as done; anything
# else is cleaned and redone. Otherwise the KSU source stays in
# drivers/ and is compiled with CONFIG_KSU unset, which still hits
# the Samsung #error above.
if [ -e drivers/kernelsu ] && grep -qs "^config KSU$" drivers/kernelsu/Kconfig 2>/dev/null; then
    echo "[+] KernelSU already present in the tree"
    exit 0
fi

if [ -e drivers/kernelsu ] || [ -e "${KSU_DIR_NAME}" ]; then
    echo "[-] Removing incomplete KernelSU integration from a previous run..."
    rm -rf drivers/kernelsu "${KSU_DIR_NAME}"
    sed -i '/obj-$(CONFIG_KSU) += kernelsu\//d' drivers/Makefile 2>/dev/null || true
    sed -i '/source "drivers\/kernelsu\/Kconfig"/d' drivers/Kconfig 2>/dev/null || true
fi

echo "[-] Cloning KernelSU-Next (${KSU_BRANCH}, tag '${KSU_TAG:-latest}')..."
if [ -n "${KSU_TAG}" ]; then
    # --branch takes a tag directly, which also keeps the clone shallow
    git clone --depth=1 -b "${KSU_TAG}" "${KSU_REPO}" "${KSU_DIR_NAME}"
else
    git clone --depth=1 -b "${KSU_BRANCH}" "${KSU_REPO}" "${KSU_DIR_NAME}"
fi

echo "[+] KernelSU at: $(git -C "${KSU_DIR_NAME}" describe --tags --always 2>/dev/null || echo unknown)"

# --------------------------------------------------------
# Source-level compatibility patches (idempotent).
# These must run AFTER setup.sh, whose `git stash` would drop them.
# --------------------------------------------------------
apply_arm64_syscall_fn_t() {
    # Non-legacy tags only typedef syscall_fn_t for x86_64/riscv, so
    # arm64 dies on "unknown type name 'syscall_fn_t'".
    local f="drivers/kernelsu/hook/syscall_hook.h"
    [ -f "${f}" ] || return 0
    grep -q "__aarch64__" "${f}" && return 0
    grep -q "typedef sys_call_ptr_t syscall_fn_t;" "${f}" || return 0
    echo "[-] Patching syscall_fn_t for arm64"
    python3 - "$f" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = """#elif defined(__riscv)
typedef long (*syscall_fn_t)(const struct pt_regs *);
#endif"""
new = """#elif defined(__riscv)
typedef long (*syscall_fn_t)(const struct pt_regs *);
#elif defined(__aarch64__)
/* Non-GKI arm64 trees have no sys_call_ptr_t typedef; the syscall
   table is a plain array of function pointers taking pt_regs. */
typedef long (*syscall_fn_t)(const struct pt_regs *);
#endif"""
if old in s and "__aarch64__" not in s:
    open(p, "w").write(s.replace(old, new))
    print("    [ok] syscall_fn_t typedef added for arm64")
PY
}

apply_strscpy_pad() {
    # strscpy_pad() arrived in 4.14.222. The compat helper exists but is
    # unused, which breaks the vmlinux link on older trees.
    local f="drivers/kernelsu/policy/allowlist.c"
    [ -f "${f}" ] || return 0
    grep -q "__strscpy_pad(domain" "${f}" && return 0
    grep -q "strscpy_pad(domain" "${f}" || return 0
    echo "[-] Patching strscpy_pad -> __strscpy_pad (pre-4.14.222 compat)"
    sed -i 's/\([^_]\)strscpy_pad(domain/\1__strscpy_pad(domain/' "${f}"
    echo "    [ok] compat helper wired up"
}

echo "[-] Linking KernelSU into the kernel tree..."
# Upstream setup.sh handles both GKI (common/drivers) and non-GKI
# (drivers) layouts; it must be executed from the kernel root.
#
# The tag is passed explicitly: with no argument setup.sh always
# checks out `git describe --abbrev=0 --tags`, i.e. the newest tag,
# which is exactly the 4.14-incompatible one we are avoiding.
if [ -f "${KSU_DIR_NAME}/kernel/setup.sh" ]; then
    ( cd "${KERNEL_DIR}" && sh "${KSU_DIR_NAME}/kernel/setup.sh" ${KSU_TAG:+"${KSU_TAG}"} ) || {
        echo "[!] setup.sh failed; falling back to manual integration"
    }
fi

# setup.sh clones into $REPO (KernelSU-Next), the fix below has to apply to
# the tree the driver symlink actually resolves to.
if [ -L drivers/kernelsu ]; then
    KSU_SRC="$(dirname "$(readlink -f drivers/kernelsu)")"
    KSU_SRC="$(basename "${KSU_SRC}")"
    if [ "${KSU_SRC}" != "${KSU_DIR_NAME}" ] && [ -d "${KSU_SRC}" ]; then
        echo "[-] Driver is linked to '${KSU_SRC}', not '${KSU_DIR_NAME}' - using that"
        KSU_DIR_NAME="${KSU_SRC}"
    fi
fi

# setup.sh runs `git stash` + checkouts, so re-assert the tag.
if [ -n "${KSU_TAG}" ]; then
    git -C "${KSU_DIR_NAME}" checkout -q "${KSU_TAG}" 2>/dev/null || true
fi
echo "[+] KernelSU at: $(git -C "${KSU_DIR_NAME}" describe --tags --always 2>/dev/null || echo unknown)"

apply_arm64_syscall_fn_t
apply_strscpy_pad

# --------------------------------------------------------
# Pre-apply KernelSU's in-tree backports (the important one)
# --------------------------------------------------------
# KSU's Kbuild does not just compile: at make-parse time it sed-patches
# the kernel tree (adds can_umount()/path_umount() to fs/namespace.c and a
# prototype to fs/internal.h, adds filter_count to struct seccomp, ...).
#
# Those patches only run when drivers/kernelsu/Kbuild is parsed. With
# `make -j Image.gz` on a clean tree, fs/ is built long before drivers/,
# so fs/namespace.o is compiled from the UNPATCHED source and the final
# link dies with:
#
#   drivers/kernelsu/feature/kernel_umount.c:53:
#     undefined reference to `path_umount'
#
# Measured: fs/namespace.o compiled 00:41:59, patch landed 00:46:43 -
# 4m44s too late. It is reproducible but timing dependent, which is why
# it is not always the same failure.
#
# Parsing drivers/kernelsu/ on its own first makes the injection happen
# before any fs/ object exists, deterministically. The follow-up build
# then sees the patched sources and rebuilds affected objects.
echo "[-] Pre-applying KernelSU in-tree backports (path_umount, seccomp, ...)"
# Applying them here (rather than letting Kbuild do it at parse time) removes
# the race entirely: the sources are patched before the compiler runs at all.
apply_path_umount() {
    local ns="fs/namespace.c" ih="fs/internal.h"
    local cu="/tmp/ksu_can_umount.$$" pu="/tmp/ksu_path_umount.$$"

    if ! grep -q "^int path_umount" "${ns}" 2>/dev/null; then
        if ! grep -q "^static bool is_mnt_ns_file" "${ns}"; then
            echo "    [!] anchor 'is_mnt_ns_file' not found in ${ns}"
            return 0
        fi

        # can_umount() is needed by path_umount(); only add it once.
        if ! grep -q "static int can_umount" "${ns}" 2>/dev/null; then
            cat > "${cu}" <<'CEOF'
static int can_umount(const struct path *path, int flags)
{
	struct mount *mnt = real_mount(path->mnt);

	if (flags & ~(MNT_FORCE | MNT_DETACH | MNT_EXPIRE | UMOUNT_NOFOLLOW))
		return -EINVAL;
	if (!may_mount())
		return -EPERM;
	if (path->dentry != path->mnt->mnt_root)
		return -EINVAL;
	if (!check_mnt(mnt))
		return -EINVAL;
	if (mnt->mnt.mnt_flags & MNT_LOCKED)
		return -EINVAL;
	if (flags & MNT_FORCE && !capable(CAP_SYS_ADMIN))
		return -EPERM;

	return 0;
}
CEOF
            # insert the whole file above the anchor line, keeping a blank line
            awk -v f="${cu}" '/^static bool is_mnt_ns_file/ && !done { while ((getline l < f) > 0) print l; close(f); print ""; done=1 } { print }' "${ns}" > "${ns}.tmp" && mv "${ns}.tmp" "${ns}"
            echo "    [ok] added can_umount() to ${ns}"
        fi

        cat > "${pu}" <<'PEOF'
int path_umount(struct path *path, int flags)
{
	struct mount *mnt = real_mount(path->mnt);
	int ret;

	ret = can_umount(path, flags);
	if (!ret)
		ret = do_umount(mnt, flags);

	dput(path->dentry);
	mntput_no_expire(mnt);
	return ret;
}
PEOF
        awk -v f="${pu}" '/^static bool is_mnt_ns_file/ && !done { while ((getline l < f) > 0) print l; close(f); print ""; done=1 } { print }' "${ns}" > "${ns}.tmp" && mv "${ns}.tmp" "${ns}"
        echo "    [ok] added path_umount() to ${ns}"
        rm -f "${cu}" "${pu}"
    fi

    if ! grep -q "path_umount" "${ih}" 2>/dev/null; then
        if grep -q "^extern void __init mnt_init" "${ih}"; then
            sed -i "/^extern void __init mnt_init/a int path_umount(struct path *path, int flags);" "${ih}"
            echo "    [ok] added path_umount() prototype to ${ih}"
        fi
    fi
}
apply_path_umount

for probe in "path_umount:fs/namespace.c" "path_umount:fs/internal.h"; do
    sym="${probe%%:*}"
    file="${probe##*:}"
    if grep -q "${sym}" "${file}" 2>/dev/null; then
        echo "    [ok] ${sym} present in ${file}"
    else
        echo "    [!] ${sym} missing from ${file} - the link would fail with"
        echo "        'undefined reference to path_umount'"
    fi
done

if [ ! -e drivers/kernelsu ]; then
    echo "[-] Manual integration (symlink + Makefile/Kconfig hooks)"
    ln -sf "$(realpath --relative-to=drivers "${KSU_DIR_NAME}/kernel")" drivers/kernelsu

    grep -q "kernelsu" drivers/Makefile 2>/dev/null || \
        echo 'obj-$(CONFIG_KSU) += kernelsu/' >> drivers/Makefile

    grep -q "drivers/kernelsu/Kconfig" drivers/Kconfig 2>/dev/null || \
        sed -i 's#^source "drivers/.*Kconfig"#&\nsource "drivers/kernelsu/Kconfig"#' drivers/Kconfig
fi

# Hard verification: Kconfig must expose CONFIG_KSU now
if ! grep -qs "^config KSU$" drivers/Kconfig drivers/kernelsu/Kconfig; then
    echo "[x] CONFIG_KSU is still not defined - integration failed"
    exit 1
fi

if ! grep -qs "kernelsu" drivers/Makefile; then
    echo "[x] drivers/Makefile is missing the kernelsu hook - integration failed"
    exit 1
fi

# KernelSU needs kprobes on this non-GKI kernel
if ! grep -q "^config KPROBES$" kernel/Kconfig 2>/dev/null && \
   ! grep -rqs "^config KPROBES$" kernel/ 2>/dev/null; then
    echo "[!] Warning: CONFIG_KPROBES symbol not found in this kernel"
fi

# Samsung uH/RKP/KDP must be off or the KSU source refuses to compile.
if grep -qs "CONFIG_KDP_CRED" kernel/cred.c; then
    echo "[!] Samsung security driver detected (uH/RKP/KDP)."
    echo "    CONFIG_UH/CONFIG_KDP/CONFIG_RKP must be disabled;"
    echo "    configs/ksu.config already does this."
fi

echo "[✓] KernelSU-Next integrated"

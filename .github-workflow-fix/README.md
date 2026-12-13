# Fixed workflow file (needs the `workflows` permission to push)

The file `build-kernel.yml.fixed` next to this README is the repaired
version of `.github/workflows/build-kernel.yml`.

This session's GitHub App token does not have the **Workflows**
permission, so Git refuses to push anything under `.github/workflows/`.
To apply it:

1. Open `.github/workflows/build-kernel.yml` in the GitHub web editor
   (or with a token/account that can push workflows).
2. Replace its content with `build-kernel.yml.fixed` and commit.

After that the "Run workflow" button will build successfully — the
pipeline was verified locally against the real Samsung source (patches,
config merge, `Image.gz` + 34 modules, flashable AnyKernel3 zip).

What changed versus the old workflow:

- Clang from `AOSP-10/prebuilts_clang_host_linux-x86_clang-r383902`
  (the GitLab mirror it used before is unreachable from runners) and
  GCC 4.9 from the LineageOS mirrors.
- `apply_patches.sh` failures now fail the job instead of being ignored.
- KernelSU-Next via `scripts/setup_kernelsu.sh`; `ksu.config` is only
  merged when the source is actually present.
- Config is produced with the kernel's `merge_config.sh` + `olddefconfig`.
- Builds `Image.gz` **and** modules, runs `modules_install`, then packs
  both into the AnyKernel3 zip.
- Cross prefix is `aarch64-linux-androidkernel-` (what this tree pins).
- Artifact upload fails loudly when no zip was produced.

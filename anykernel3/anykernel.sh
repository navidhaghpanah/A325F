### AnyKernel3 Configuration for Samsung Galaxy A32 4G (SM-A325F)
### Kali NetHunter Kernel Edition
###
### Variable names MUST stay lowercase (block, is_slot_device,
### ramdisk_compression, patch_vbmeta_flag) - that is what ak3-core.sh reads.
### The previous version used uppercase names, which AnyKernel3 ignored.

properties() { '
kernel.string=Kali NetHunter Kernel for Samsung Galaxy A32 4G (SM-A325F)
do.devicecheck=1
do.modules=0
do.systemless=0
do.cleanup=1
do.cleanuponabort=0
device.name1=a32
device.name2=a325f
device.name3=a325fn
device.name4=SM-A325F
device.name5=SM-A325FN
supported.versions=11, 12, 13, 14
supported.patchlevels=
supported.vendorpatchlevels=
'; }

## AnyKernel install
## boot files attributes
boot_attributes() {
set_perm_recursive 0 0 755 644 $RAMDISK/*;
set_perm_recursive 0 0 750 750 $RAMDISK/init* $RAMDISK/sbin;
} # end attributes

## boot shell variables
# Samsung MTK devices: /dev/block/by-name/boot, not A/B
# Auto-detect the boot block instead of hardcoding one path. On this
# MTK/Samsung TWRP the canonical /dev/block/by-name/boot symlink is not
# always present (the real node lives under /dev/block/bootdevice/by-name/
# or another prefix), so a hardcoded block= made AK3 abort with
# "Unable to determine partition. Aborting." Leaving block empty lets
# ak3-core.sh's find_block() search the common locations for us. We also
# resolve the block ourselves (see find_boot_block + the call just before
# write_boot) so even deep MTK layouts like /dev/block/platform/<soc>/by-name/
# boot - which AK3's shallow find_block misses - are handled.
block=;
blockname=boot;
blockdev="/dev/block/by-name/boot /dev/block/bootdevice/by-name/boot";

# Runtime boot-block probe. Runs on the device at flash time (TWRP recovery
# shell), not during the CI build. Tries, in order:
#   1) the usual by-name nodes (handles bootdevice/by-name and friends)
#   2) one- and two-level by-name globs (MediaTek platform/<soc>/by-name)
#   3) a full recursive scan of /dev/block for any *by-name/boot node
# Prints the resolved block device path on stdout, or nothing if not found.
find_boot_block() {
  local b p
  for b in /dev/block/by-name/boot /dev/block/bootdevice/by-name/boot \
           /dev/block/platform/*/by-name/boot \
           /dev/block/platform/*/*/by-name/boot \
           /dev/block/soc/*/by-name/boot \
           /dev/block/*/by-name/boot; do
    for p in $b; do
      [ -b "$p" ] && { readlink -f "$p"; return; }
    done
  done
  # deepest fallback: scan the whole tree for a by-name/boot node
  b=$(find /dev/block -type b -o -type l 2>/dev/null | grep -E '/by-name/boot$' | head -n1)
  [ -n "$b" ] && { readlink -f "$b"; return; }
  return 1
}
is_slot_device=0;
ramdisk_compression=auto;
patch_vbmeta_flag=auto;

## import patching functions/variables and setup patching - see for reference
. tools/ak3-core.sh;

## --------------------------------------------------------
## install_modules
##
## AK3's own do_modules is gated on /data/data/me.weishu.kernelsu,
## which is the *upstream* KernelSU manager. This kernel ships
## KernelSU-Next (com.rifsxd.ksunext), so that gate always fails and
## the external-adapter drivers would never be installed. On top of
## that, do_modules runs *after* this script, so on a first install -
## when no manager exists yet - it prints "Skipped!" regardless.
##
## So install the kernel-helper module ourselves, straight from
## modules/. It is a plain KernelSU/Magisk module directory:
## system/lib/modules holds the .ko files plus the depmod index, so
## modprobe can resolve names, and post-fs-data.sh removes the whole
## thing if a different kernel is ever booted.
## --------------------------------------------------------
install_modules() {
  local moddir=/data/adb/modules/ak3-helper

  if [ ! -d "$AKHOME/modules" ] || [ -z "$(find "$AKHOME/modules" -name '*.ko' 2>/dev/null)" ]; then
    ui_print "[-] No kernel modules in this package";
    return 0;
  fi

  ui_print " ";
  ui_print " Installing kernel modules...";

  # KernelSU keeps modules on its own image; mount it writable so the
  # files land in the real module store instead of a lost /data/adb.
  local umountksu="";
  if [ -d /data/adb/ksu ]; then
    [ -f /data/adb/ksu/modules.img ] && cp -f /data/adb/ksu/modules.img /data/adb/ksu/modules_update.img;
    if [ ! -f /data/adb/ksu/modules_update.img ]; then
      /system/bin/make_ext4fs -b 1024 -l 256M /data/adb/ksu/modules_update.img 2>/dev/null \
        || /system/bin/mke2fs -b 1024 -t ext4 /data/adb/ksu/modules_update.img 256M 2>/dev/null;
    fi
    if [ -f /data/adb/ksu/modules_update.img ]; then
      mkdir -p /data/adb/modules_update 2>/dev/null;
      mount -t ext4 -o rw /data/adb/ksu/modules_update.img /data/adb/modules_update 2>/dev/null \
        && umountksu=1;
      [ "$umountksu" ] && moddir=/data/adb/modules_update/ak3-helper;
      touch /data/adb/ksu/update 2>/dev/null;
    fi;
  fi;

  rm -rf "$moddir";
  mkdir -p "$moddir" 2>/dev/null || {
    ui_print "[-] /data is not mounted - skipping modules";
    [ "$umountksu" ] && umount /data/adb/modules_update 2>/dev/null;
    return 0;
  };

  # Copy the helper module tree. -L because the payload must be real
  # files: a symlink would break once the update image is unmounted.
  cp -rfL "$AKHOME/modules/." "$moddir/" 2>/dev/null;
  chmod 755 "$moddir/post-fs-data.sh" 2>/dev/null;
  touch "$moddir/update" 2>/dev/null;

  # KernelSU-Next keeps ksud outside the module store; install it from
  # the manager APK now, or module hooks have nothing to run them.
  if [ ! -f /data/adb/ksud ]; then
    for apk in /data/app/*/com.rifsxd.ksunext* /data/app/*/me.weishu.kernelsu*; do
      [ -d "$apk" ] || continue;
      for so in "$apk"/lib/*/libksud.so; do
        [ -f "$so" ] && cp -f "$so" /data/adb/ksud && chmod 755 /data/adb/ksud && break 2;
      done;
    done;
  fi;

  ui_print "    $(find "$moddir" -name '*.ko' 2>/dev/null | wc -l) modules -> $moddir";
  ui_print "    they activate after the first boot with KernelSU";

  [ "$umountksu" ] && umount /data/adb/modules_update 2>/dev/null;
  return 0;
}

## AnyKernel install
ui_print " ";
ui_print "==========================================";
ui_print "    Kali NetHunter Kernel for A32 4G      ";
ui_print "       Model: Samsung SM-A325F / MT6769   ";
ui_print "==========================================";
ui_print " ";

# Split the existing boot image, patch the ramdisk (AVB/verity),
# then repack and flash. write_boot handles both steps.
# Image.gz is shipped, not Image.gz-dtb: this tree leaves
# CONFIG_BUILD_ARM64_APPENDED_DTB_IMAGE unset, so the stock boot.img's
# own kernel_dtb must stay in place.
# Resolve the boot block ourselves first so AK3 uses our (deeper) detection
# instead of aborting with "Unable to determine partition" when its own
# find_block() cannot locate the node.
[ -z "$block" ] && block=$(find_boot_block);
if [ -z "$block" ]; then
  ui_print "[-] Could not locate the boot partition automatically.";
  ui_print "[-] Please report the output of: ls -l /dev/block/by-name/ | grep boot";
  abort;
fi
write_boot;

install_modules;

ui_print " ";
ui_print "[-] Flashing finished successfully!";
ui_print "[-] Reboot and enjoy Kali NetHunter on A325F!";

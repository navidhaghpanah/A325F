### AnyKernel3 Configuration for Samsung Galaxy A32 4G (SM-A325F)
### Kali NetHunter Kernel Edition
###
### NOTE: the boot partition is configured via the UPPERCASE variable BLOCK
### below. Current AnyKernel3 (osm0sis/master) reads BLOCK inside flash_boot();
### a lowercase "block=" is silently ignored and flashing aborts with
### "Unable to determine partition. Aborting...". The other flags
### (is_slot_device, ramdisk_compression, patch_vbmeta_flag) are read as written.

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
# setup_ak runs this at source time. This zip ships no /ramdisk files,
# so the directory is already gone (setup_ak removes the empty placeholder
# tree) - skip instead of chown/find-ing a path that does not exist.
[ -d "$RAMDISK" ] || return 0;
set_perm_recursive 0 0 755 644 $RAMDISK/*;
set_perm_recursive 0 0 750 750 $RAMDISK/init* $RAMDISK/sbin;
} # end attributes

## boot shell variables
# Samsung MTK devices: /dev/block/by-name/boot, not A/B
#
# IMPORTANT: current AnyKernel3 (osm0sis/master) reads the UPPERCASE
# variable BLOCK in flash_boot() to pick the target partition. An older
# convention used lowercase "block", but master only honours BLOCK, so a
# lowercase "block=" is silently ignored and flash_boot aborts with
# "Unable to determine partition. Aborting...". We set BLOCK directly to
# the boot node (which exists on this device's TWRP) and add a fallback
# probe for layouts where the by-name symlink is not exposed.
BLOCK=/dev/block/by-name/boot;
is_slot_device=0;
ramdisk_compression=auto;
patch_vbmeta_flag=auto;

# Fallback probe (runs on-device at flash time, in the TWRP recovery shell).
# If the canonical by-name node is missing, scan the common MTK/Samsung
# layouts for any *by-name/boot node.
if [ ! -e "$BLOCK" ]; then
  for cand in /dev/block/bootdevice/by-name/boot \
              /dev/block/platform/*/by-name/boot \
              /dev/block/platform/*/*/by-name/boot \
              /dev/block/soc/*/by-name/boot \
              /dev/block/*/by-name/boot; do
    for c in $cand; do
      [ -e "$c" ] && { BLOCK="$c"; break 2; }
    done
  done
fi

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

  # TWRP leaves /data unmounted when it cannot decrypt it. mkdir -p would
  # then silently succeed on the recovery ramdisk, every file copied below
  # would vanish on reboot, and the flash would still look successful.
  # Verify /data is a real mounted filesystem before writing anything.
  if ! mount | grep -q ' /data '; then
    mount /data 2>/dev/null;
  fi;
  if ! mount | grep -q ' /data '; then
    ui_print "[-] /data is not mounted - modules NOT installed";
    ui_print "[-] In TWRP: Settings > Decrypt Data, then reflash this zip";
    return 0;
  fi;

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

  # Stage and validate the module before replacing any working copy.
  # Keep the stage/backup beside moddir so renames stay on one filesystem.
  local stagedir="${moddir}.tmp";
  local backupdir="${moddir}.old";
  local expected_modules actual_modules;
  rm -rf "$stagedir" 2>/dev/null;
  if [ ! -e "$moddir" ] && [ -e "$backupdir" ]; then
    mv "$backupdir" "$moddir" 2>/dev/null || {
      ui_print "[-] Could not restore the previous module install";
      [ "$umountksu" ] && umount /data/adb/modules_update 2>/dev/null;
      return 1;
    };
  elif [ -e "$moddir" ] && [ -e "$backupdir" ]; then
    rm -rf "$backupdir" 2>/dev/null;
  fi;
  mkdir -p "$stagedir" 2>/dev/null || {
    ui_print "[-] Could not create a staging directory for kernel modules";
    [ "$umountksu" ] && umount /data/adb/modules_update 2>/dev/null;
    return 1;
  };

  # Copy the helper module tree. -L because the payload must be real
  # files: a symlink would break once the update image is unmounted.
  if ! cp -rfL "$AKHOME/modules/." "$stagedir/" 2>/dev/null; then
    ui_print "[-] Could not copy kernel modules; existing install was kept";
    rm -rf "$stagedir" 2>/dev/null;
    [ "$umountksu" ] && umount /data/adb/modules_update 2>/dev/null;
    return 1;
  fi;

  expected_modules="$(find "$AKHOME/modules" -name '*.ko' 2>/dev/null | wc -l)";
  actual_modules="$(find "$stagedir" -name '*.ko' 2>/dev/null | wc -l)";
  if [ "$actual_modules" -ne "$expected_modules" ] || [ ! -f "$stagedir/post-fs-data.sh" ] || [ ! -f "$stagedir/module.prop" ]; then
    ui_print "[-] Staged kernel modules are incomplete; existing install was kept";
    rm -rf "$stagedir" 2>/dev/null;
    [ "$umountksu" ] && umount /data/adb/modules_update 2>/dev/null;
    return 1;
  fi;

  chmod 755 "$stagedir/post-fs-data.sh" 2>/dev/null || {
    ui_print "[-] Could not set module hook permissions; existing install was kept";
    rm -rf "$stagedir" 2>/dev/null;
    [ "$umountksu" ] && umount /data/adb/modules_update 2>/dev/null;
    return 1;
  };
  touch "$stagedir/update" 2>/dev/null || {
    ui_print "[-] Could not mark the module for update; existing install was kept";
    rm -rf "$stagedir" 2>/dev/null;
    [ "$umountksu" ] && umount /data/adb/modules_update 2>/dev/null;
    return 1;
  };

  if [ -e "$moddir" ] && ! mv "$moddir" "$backupdir" 2>/dev/null; then
    ui_print "[-] Could not preserve the existing module install";
    rm -rf "$stagedir" 2>/dev/null;
    [ "$umountksu" ] && umount /data/adb/modules_update 2>/dev/null;
    return 1;
  fi;
  if ! mv "$stagedir" "$moddir" 2>/dev/null; then
    ui_print "[-] Could not activate staged modules; restoring the previous install";
    [ -e "$backupdir" ] && mv "$backupdir" "$moddir" 2>/dev/null;
    rm -rf "$stagedir" 2>/dev/null;
    [ "$umountksu" ] && umount /data/adb/modules_update 2>/dev/null;
    return 1;
  fi;
  rm -rf "$backupdir" 2>/dev/null;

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
  ui_print "    Magisk > Modules will show: $(grep '^name=' "$moddir/module.prop" 2>/dev/null | cut -d= -f2-)";
  ui_print "    (activates after the next reboot)";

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

# Sanity-check that BLOCK resolved to a real node; otherwise AK3 would abort
# with "Unable to determine partition".
if [ ! -e "$BLOCK" ]; then
  ui_print "[-] Could not locate the boot partition automatically.";
  ui_print "[-] Please report: ls -l /dev/block/by-name/ | grep boot";
  abort;
fi

# Kernel-only install via the split path (no ramdisk changes in this zip):
#
#   split_boot  - dd the boot partition to boot.img and unpack it into
#                 split_img/ (kernel, kernel_dtb, ramdisk.cpio, header).
#   flash_boot  - drop our Image.gz in as the kernel, repack against the
#                 original header/ramdisk/kernel_dtb, and write it back.
#
# This pair is MANDATORY, in this order. write_boot (= repack_ramdisk +
# flash_boot) without a preceding split_boot/dump_boot was exactly the
# "Repacking image failed. Aborting..." flash error: boot.img and
# split_img/ would never exist, so magiskboot repack (ak3-core.sh) had
# no source image to read. split_boot/flash_boot also skip the ramdisk
# unpack/repack round trip entirely, which is what we want since this
# package ships no /ramdisk files - the stock ramdisk.cpio only
# round-trips through magiskboot's recompress-to-original-format.
#
# Image.gz is shipped, not Image.gz-dtb: this tree leaves
# CONFIG_BUILD_ARM64_APPENDED_DTB_IMAGE unset, so the stock boot.img's
# own kernel_dtb must stay in place. flash_boot keeps it: it only drops
# kernel_dtb when the new kernel file itself ends in *-dtb.
split_boot;
flash_boot;

install_modules || abort;

ui_print " ";
ui_print "[-] Flashing finished successfully!";
ui_print "[-] Reboot and enjoy Kali NetHunter on A325F!";

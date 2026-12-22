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
## ... (بدون تغییر - همون بلوک install_modules قبلی) ...
## --------------------------------------------------------
install_modules() {
  local moddir=/data/adb/modules/ak3-helper

  if [ ! -d "$AKHOME/modules" ] || [ -z "$(find "$AKHOME/modules" -name '*.ko' 2>/dev/null)" ]; then
    ui_print "[-] No kernel modules in this package";
    return 0;
  fi

  ui_print " ";
  ui_print " Installing kernel modules...";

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

  cp -rfL "$AKHOME/modules/." "$moddir/" 2>/dev/null;
  chmod 755 "$moddir/post-fs-data.sh" 2>/dev/null;
  touch "$moddir/update" 2>/dev/null;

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

# Sanity-check that BLOCK resolved to a real node; otherwise AK3 would abort
# with "Unable to determine partition".
if [ ! -e "$BLOCK" ]; then
  ui_print "[-] Could not locate the boot partition automatically.";
  ui_print "[-] Please report: ls -l /dev/block/by-name/ | grep boot";
  abort;
fi
write_boot;

install_modules;

ui_print " ";
ui_print "[-] Flashing finished successfully!";
ui_print "[-] Reboot and enjoy Kali NetHunter on A325F!";

### AnyKernel3 Configuration for Samsung Galaxy A32 4G (SM-A325F)
### Kali NetHunter Kernel Edition
###
### Variable names MUST stay lowercase (block, is_slot_device,
### ramdisk_compression, patch_vbmeta_flag) - that is what ak3-core.sh reads.
### The previous version used uppercase names, which AnyKernel3 ignored.

properties() { '
kernel.string=Kali NetHunter Kernel for Samsung Galaxy A32 4G (SM-A325F)
do.devicecheck=1
do.modules=1
do.systemless=1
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
block=/dev/block/by-name/boot;
is_slot_device=0;
ramdisk_compression=auto;
patch_vbmeta_flag=auto;

## import patching functions/variables and setup patching - see for reference
. tools/ak3-core.sh;

## AnyKernel install
ui_print " ";
ui_print "==========================================";
ui_print "    Kali NetHunter Kernel for A32 4G      ";
ui_print "       Model: Samsung SM-A325F / MT6769   ";
ui_print "==========================================";
ui_print " ";

# Split the existing boot image, patch the ramdisk (AVB/verity),
# then repack and flash. write_boot handles both steps.
# Image.gz-dtb is used when the DTB is appended after Image.gz,
# otherwise Image.gz; ak3-core picks whichever file is present.
write_boot;

ui_print " ";
ui_print "[-] Flashing finished successfully!";
ui_print "[-] Reboot and enjoy Kali NetHunter on A325F!";

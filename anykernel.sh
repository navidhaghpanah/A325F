### AnyKernel3 Configuration for Samsung Galaxy A32 4G (SM-A325F)
### NetHunter Kernel Edition

properties() { '
kernel.string=Kali NetHunter Kernel for Samsung Galaxy A32 4G (SM-A325F)
do.devicecheck=1
do.modules=1
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
device.name1=a32
device.name2=a325f
device.name3=SM-A325F
device.name4=SM-A325M
device.name5=k69v1_64_titan_marmot
supported.versions=11, 12, 13, 14
'; }

# Shell Variables
block=/dev/block/by-name/boot;
is_slot_device=0;
ramdisk_compression=auto;
patch_cmdline=0;

## AnyKernel methods (DO NOT CHANGE)
# import patching functions/variables - see for reference
. tools/ak3-core.sh;

## AnyKernel install
ui_print " ";
ui_print "==========================================";
ui_print "    Kali NetHunter Kernel for A32 4G      ";
ui_print "       Model: Samsung SM-A325F / MT6769   ";
ui_print "==========================================";
ui_print " ";

# Flash Kernel
split_boot;
flash_boot;

# Install Modules if present
if [ -d $home/modules ]; then
    ui_print " ";
    ui_print "[-] Installing NetHunter Kernel Modules...";
    cp -r $home/modules /data/local/nh_modules 2>/dev/null;
    chmod -R 755 /data/local/nh_modules 2>/dev/null;
fi;

ui_print " ";
ui_print "[-] Flashing finished successfully!";
ui_print "[-] Reboot and enjoy Kali NetHunter on A325F!";

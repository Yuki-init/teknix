# TekNix on the Anbernic H700 handhelds: the device tree that model.txt names (model=<name>), then the kernel.
# U-Boot runs it as boot.scr (bootstd's script method), compiled by builder/build-image.sh with mkimage -T script.
# @...@ are filled in by the build. model.txt is loaded at ramdisk_addr_r: this script runs from scriptaddr.
setenv model @MODEL_DEFAULT@
if load ${devtype} ${devnum}:${distro_bootpart} ${ramdisk_addr_r} model.txt; then
	env import -t -r ${ramdisk_addr_r} ${filesize} model
fi
if load ${devtype} ${devnum}:${distro_bootpart} ${fdt_addr_r} dtbs/@DTB_PREFIX@${model}.dtb; then
	echo "TekNix: ${model}"
else
	echo "TekNix: no device tree for model=${model} (model.txt), starting as @MODEL_DEFAULT@"
	load ${devtype} ${devnum}:${distro_bootpart} ${fdt_addr_r} dtbs/@DTB_PREFIX@@MODEL_DEFAULT@.dtb
fi
load ${devtype} ${devnum}:${distro_bootpart} ${kernel_addr_r} Image
setenv bootargs "root=PARTUUID=@ROOT_PARTUUID@ rw rootwait @KERNEL_CMDLINE@"
booti ${kernel_addr_r} - ${fdt_addr_r}

# Boards

Each folder holds a `board.conf`, sourced by the image builder, plus anything only that device needs (patches,
kernel config fragment, overlays, device tools). Values marked `TODO` are not checked yet.

Fields:
- `BOARD`, `BOARD_NAME`: id and display name
- `SOC`, `KERNEL_FAMILY`: chip, and the kernel build it shares with other boards
- `DTB`: device tree, as built in arch/arm64/boot/dts (`embedded` when the kernel carries it)
- `BOOT_METHOD`: `android-bootimg` or `uboot-extlinux`
- `UBOOT_DEFCONFIG`: U-Boot build for uboot-extlinux boards (mainline U-Boot)
- `BL31`: `tfa:<PLAT>` (TF-A built from source) or `rkbin:<path under rkbin/bin>` (Rockchip blob)
- `TPL`: Rockchip DDR init blob, `rkbin:<path>`
- `UBOOT_IMAGE`, `UBOOT_OFFSET_KB`: the file U-Boot produces and where it goes on the SD card
- `GPU`: the Vulkan/GL stack
- `RAM_MB`, `DISPLAYS`: used to pick the profiles
- `PROFILES`: sessions this board offers; the first is the default
- `FIRMWARE`: proprietary firmware the board needs, staged outside the repo

# TekNix build
#   make <board>     boot firmware for one board, in out/<board>/
#   make <board>-image  the board's root filesystem image (builder/build-image.sh; boards with an image.sh)
#   make release RELEASE="<board>..."  the release files of built images in out/release/<version>/ (builder/release.sh)
#   make <family>-kernel  a kernel family from kernels/<family> (builder/build-kernel.sh)
#   make <family>    every board of a chip family (h700, rk356x, mt6893)
#   make all         every board
#   make fetch       clone the pinned sources (builder/sources.conf) into work/src
#   make list        boards and families
#   make clean       remove work/build and out/<board> (built packages are in teknix-packages); distclean also removes work
# Builds run natively (aarch64) in a rootless sandbox, builder/box.sh. Set TEKNIX_TOOLCHAIN to use another toolchain.

FAMILY_h700   := anbernic-h700
FAMILY_rk356x := rgb30 rgds
FAMILY_mt6893 := rp4pro
FAMILIES      := h700 rk356x mt6893
BOARDS        := $(foreach f,$(FAMILIES),$(FAMILY_$(f)))

BOX := builder/box.sh
KERNELS := $(patsubst kernels/%/config.fragment,%-kernel,$(wildcard kernels/*/config.fragment))
IMAGES := $(patsubst boards/%/image.sh,%-image,$(wildcard boards/*/image.sh))

.PHONY: all list fetch release clean distclean $(FAMILIES) $(BOARDS) $(IMAGES) $(KERNELS)
.DEFAULT_GOAL := list

all: $(BOARDS)

$(foreach f,$(FAMILIES),$(eval $(f): $(FAMILY_$(f))))

$(BOARDS): work/.fetched
	$(BOX) bash builder/build-boot.sh $@

# Needs user namespaces and the network; runs on the host, not in box.sh (it uses chroot and mkfs.ext4).
$(KERNELS): work/.fetched
	$(BOX) bash builder/build-kernel.sh $(@:-kernel=)

$(IMAGES):
	builder/build-image.sh $(@:-image=)

# The boards of the current release (images built first: make <board>-image)
RELEASE ?= anbernic-h700 rp4pro
release:
	builder/release.sh $(RELEASE)

# Re-fetch when the pinned versions change.
work/.fetched: builder/sources.conf
	$(BOX) bash builder/fetch.sh
	@touch $@

fetch:
	$(BOX) bash builder/fetch.sh
	@touch work/.fetched

list:
	@echo "Families and boards:"
	@$(foreach f,$(FAMILIES),echo "  $(f): $(FAMILY_$(f))";)
	@echo "Kernels: $(KERNELS)"
	@echo "Images: $(IMAGES)"
	@echo "Targets: make <board> | make <family> | make <board>-image | make release | make all | make fetch | make clean | make distclean"

clean:
	rm -rf work/build $(addprefix out/,$(BOARDS))

distclean: clean
	rm -rf work

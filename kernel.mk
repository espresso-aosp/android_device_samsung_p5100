#
# Inline kernel build for stock AOSP 4.1.x (Galaxy Tab 2 "espresso" family)
#
# Stock 4.1 has no integrated kernel building: boot.img just expects a file
# called $(PRODUCT_OUT)/kernel to exist.  This makefile provides it, building
# the kernel from source the way CyanogenMod's build/core/tasks/kernel.mk
# does, but with real make dependencies for the kernel modules so that
# `make systemimage` alone can never pack an image without them.
#
# It is included from each device's Android.mk and is a no-op on a CM tree
# (CM already has its own build/core/tasks/kernel.mk).
#
# Variables (set in BoardConfig.mk):
#   TARGET_KERNEL_SOURCE   kernel source dir, relative to the tree top
#   TARGET_KERNEL_CONFIG   defconfig name, e.g. cyanogenmod_p3110_defconfig
#   TARGET_PREBUILT_KERNEL optional: use this zImage instead of building
#                          (wins over TARGET_KERNEL_SOURCE; modules are then
#                          your problem, e.g. PRODUCT_COPY_FILES)
# Optional overrides:
#   KERNEL_CROSS_COMPILE   toolchain prefix (default: prebuilt arm-eabi-4.6)
#   KERNEL_MODULE_LIST     .ko paths relative to the kernel out dir, flattened
#                          into /system/lib/modules
#                          (default: drivers/net/wireless/bcmdhd/dhd.ko)
#
# Convenience targets:
#   make espresso-kernel        build only the kernel and modules
#   make espresso-kernel-clean  delete the kernel out dir
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#

# CM has integrated kernel building; do nothing there.
ifeq ($(wildcard build/core/tasks/kernel.mk),)
# Only define the rules once, however many Android.mk files include us.
ifndef ESPRESSO_KERNEL_MK_INCLUDED
ESPRESSO_KERNEL_MK_INCLUDED := true

ifneq ($(strip $(TARGET_PREBUILT_KERNEL)),)

# ---- prebuilt kernel -------------------------------------------------------
ifneq ($(strip $(TARGET_KERNEL_SOURCE)),)
$(warning kernel.mk: TARGET_PREBUILT_KERNEL is set, so $(TARGET_KERNEL_SOURCE) is NOT built. Remove TARGET_PREBUILT_KERNEL (and any PRODUCT_COPY_FILES entries for kernel/dhd.ko) to build the kernel inline.)
endif
$(eval $(call copy-one-file,$(TARGET_PREBUILT_KERNEL),$(PRODUCT_OUT)/kernel))

.PHONY: espresso-kernel
espresso-kernel: $(PRODUCT_OUT)/kernel

else ifneq ($(strip $(TARGET_KERNEL_SOURCE)),)

# ---- build from source -----------------------------------------------------
KERNEL_SRC            := $(TARGET_KERNEL_SOURCE)
KERNEL_DEFCONFIG      := $(TARGET_KERNEL_CONFIG)
KERNEL_OUT            := $(TARGET_OUT_INTERMEDIATES)/KERNEL_OBJ
KERNEL_CONFIG         := $(KERNEL_OUT)/.config
KERNEL_ZIMAGE         := $(KERNEL_OUT)/arch/arm/boot/zImage
KERNEL_CROSS_COMPILE  ?= $(CURDIR)/prebuilts/gcc/$(HOST_PREBUILT_TAG)/arm/arm-eabi-4.6/bin/arm-eabi-
KERNEL_MODULE_LIST    ?= drivers/net/wireless/bcmdhd/dhd.ko

ifeq ($(wildcard $(KERNEL_SRC)/Makefile),)
$(error Kernel source not found in $(KERNEL_SRC). Sync it (see manifests/espresso.xml) or set TARGET_PREBUILT_KERNEL)
endif
ifeq ($(strip $(KERNEL_DEFCONFIG)),)
$(error TARGET_KERNEL_CONFIG is not set in BoardConfig.mk)
endif
ifeq ($(wildcard $(KERNEL_SRC)/arch/arm/configs/$(KERNEL_DEFCONFIG)),)
$(error $(KERNEL_DEFCONFIG) not found in $(KERNEL_SRC)/arch/arm/configs)
endif
ifeq ($(wildcard $(KERNEL_CROSS_COMPILE)gcc),)
$(error Kernel toolchain $(KERNEL_CROSS_COMPILE)gcc not found; set KERNEL_CROSS_COMPILE in BoardConfig.mk)
endif

# The recipe lines using this are prefixed with '+': make only hands its -j job slots to
# lines that contain a literal $(MAKE), and ours goes through this variable.
# O= must be absolute for the kernel's out-of-tree build.
KERNEL_MAKE := $(MAKE) -C $(KERNEL_SRC) O=$(abspath $(KERNEL_OUT)) ARCH=arm CROSS_COMPILE=$(KERNEL_CROSS_COMPILE)

# Empty phony target used to force the kernel's own make to run every time;
# it is a quick no-op when nothing changed and only touches files it rebuilds.
.PHONY: espresso-kernel-force
espresso-kernel-force:

$(KERNEL_OUT):
	$(hide) mkdir -p $@

# Re-run defconfig whenever the defconfig itself changes.
$(KERNEL_CONFIG): $(KERNEL_SRC)/arch/arm/configs/$(KERNEL_DEFCONFIG) | $(KERNEL_OUT)
	@echo "Kernel: configuring $(KERNEL_DEFCONFIG)"
	+$(hide) $(KERNEL_MAKE) $(KERNEL_DEFCONFIG)

# zImage and modules come from one invocation so they always match
# (vermagic / LOCALVERSION_AUTO).
$(KERNEL_ZIMAGE): $(KERNEL_CONFIG) espresso-kernel-force
	@echo "Kernel: building zImage and modules"
	+$(hide) $(KERNEL_MAKE) zImage modules

# boot.img consumes $(PRODUCT_OUT)/kernel.
$(eval $(call copy-one-file,$(KERNEL_ZIMAGE),$(PRODUCT_OUT)/kernel))

# Each module: depends on the kernel build, copied flat into /system/lib/modules
# and registered with the system image.
define espresso-kernel-module
$$(KERNEL_OUT)/$(1): $$(KERNEL_ZIMAGE)
$$(eval $$(call copy-one-file,$$(KERNEL_OUT)/$(1),$$(TARGET_OUT)/lib/modules/$(notdir $(1))))
ALL_DEFAULT_INSTALLED_MODULES += $$(TARGET_OUT)/lib/modules/$(notdir $(1))
espresso-kernel-modules += $$(TARGET_OUT)/lib/modules/$(notdir $(1))
endef
espresso-kernel-modules :=
$(foreach m,$(KERNEL_MODULE_LIST),$(eval $(call espresso-kernel-module,$(m))))

.PHONY: espresso-kernel espresso-kernel-clean
espresso-kernel: $(PRODUCT_OUT)/kernel $(espresso-kernel-modules)

espresso-kernel-clean:
	$(hide) rm -rf $(KERNEL_OUT)

endif # prebuilt / source
endif # ESPRESSO_KERNEL_MK_INCLUDED
endif # not CM

# Bare-metal ESP32-S2 hello world for QEMU.
#
#   make              build build/flash.bin
#   make qemu         build, then boot that image in QEMU
#   make dump         disassemble build/hello.elf
#   make clean
#
# QEMU boots the ROM image from flash offset 0x1000.
# Quit QEMU with Ctrl-A, then X.

XT_ROOT ?= $(HOME)/.local/xtensa-esp-elf/xtensa-esp-elf
XT      := $(XT_ROOT)/bin/xtensa-esp32s2-elf-gcc
OBJDUMP := $(XT_ROOT)/bin/xtensa-esp32s2-elf-objdump
SIZE    := $(XT_ROOT)/bin/xtensa-esp32s2-elf-size
HOSTCC  ?= gcc
QEMU    ?= $(HOME)/.local/src/qemu-esp32s2/build/qemu-system-xtensa

BUILD   := build
LD      := hw/xtensa/esp32s2.ld
SRCS    := hw/xtensa/start.S hw/xtensa/uart.S

ASFLAGS := -mabi=call0 -mtext-section-literals -mlongcalls -ffreestanding
LDFLAGS := -mabi=call0 -nostdlib -Wl,-T,$(LD) -Wl,-e,_start

.PHONY: all qemu dump clean toolchain-check

all: toolchain-check $(BUILD)/flash.bin

toolchain-check:
	@test -x "$(XT)" || { \
	  echo "missing $(XT)"; \
	  echo "install the Xtensa toolchain under $(XT_ROOT)"; \
	  exit 1; }

$(BUILD):
	mkdir -p $(BUILD)

$(BUILD)/elf2espimg: tools/elf2espimg.c | $(BUILD)
	$(HOSTCC) -O2 -o $@ $<

$(BUILD)/hello.elf: $(SRCS) $(LD) | $(BUILD)
	$(XT) $(ASFLAGS) $(LDFLAGS) -o $@ $(SRCS)
	$(SIZE) $@

$(BUILD)/hello.bin: $(BUILD)/hello.elf $(BUILD)/elf2espimg
	$(BUILD)/elf2espimg $< $@

$(BUILD)/flash.bin: $(BUILD)/hello.bin
	dd if=/dev/zero of=$@ bs=4096 count=1024 status=none
	dd if=$< of=$@ bs=4096 seek=1 conv=notrunc status=none

dump: $(BUILD)/hello.elf
	$(OBJDUMP) -d $<

qemu: $(BUILD)/flash.bin
	@test -x "$(QEMU)" || { \
	  echo "missing $(QEMU)"; \
	  echo "build it with: tools/build-qemu.sh"; \
	  exit 1; }
	$(QEMU) -M esp32s2 -drive file=$(BUILD)/flash.bin,if=mtd,format=raw \
	  -nographic -serial stdio -monitor none

clean:
	rm -rf $(BUILD)

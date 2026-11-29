# Makefile - Automotive Bootloader, Milestone 2 (v0.2.0-m2)
.RECIPEPREFIX = >

VERSION      := 0.2.0-m2
BUILD        := build
REL          := releases
STAGE        := $(BUILD)/stage
ARCHIVE      := $(REL)/bootloader-v$(VERSION).zip

CROSS        := arm-none-eabi-
CC           := $(CROSS)gcc
OBJCOPY      := $(CROSS)objcopy
SIZE         := $(CROSS)size
QEMU         := qemu-system-arm
QEMU_MACHINE := netduinoplus2
PYTHON       := python3

WERROR       ?= -Werror

SRCS         := bootloader/src/startup.c bootloader/src/uart.c bootloader/src/log.c \
                bootloader/src/crc32.c bootloader/src/timebase.c \
                bootloader/src/shared_cfg.c bootloader/src/slot.c bootloader/src/main.c
OBJS         := $(patsubst bootloader/src/%.c,$(BUILD)/%.o,$(SRCS))
LDSCRIPT     := bootloader/linker/bootloader.ld

SLOT_A_ADDR  := 0x0800C000
SLOT_A_IMG   := $(BUILD)/slotA.bin

CPUFLAGS     := -mcpu=cortex-m4 -mthumb -mfloat-abi=soft
CFLAGS       := $(CPUFLAGS) -std=c11 -Os -g3 -Wall -Wextra $(WERROR) \
                -ffreestanding -fno-builtin -fno-tree-loop-distribute-patterns \
                -ffunction-sections -fdata-sections -MMD -MP \
                -Ibootloader/inc -DBL_VERSION='"$(VERSION)"'
LDFLAGS      := $(CPUFLAGS) -nostdlib -nostartfiles -T$(LDSCRIPT) \
                -Wl,--gc-sections -Wl,-Map=$(BUILD)/bootloader.map

.PHONY: all run run-slota check check-slota testimg clean distclean release

all: $(BUILD)/bootloader.bin

$(BUILD):
> mkdir -p $(BUILD)

$(BUILD)/%.o: bootloader/src/%.c | $(BUILD)
> $(CC) $(CFLAGS) -c $< -o $@

$(BUILD)/bootloader.elf: $(OBJS) $(LDSCRIPT)
> $(CC) $(OBJS) $(LDFLAGS) -lgcc -o $@
> $(SIZE) $@

$(BUILD)/bootloader.bin: $(BUILD)/bootloader.elf
> $(OBJCOPY) -O binary $< $@

# Valid test image for Slot A (header + tiny payload)
$(SLOT_A_IMG): tools/mkimage.py | $(BUILD)
> $(PYTHON) tools/mkimage.py $@ $(SLOT_A_ADDR)

testimg: $(SLOT_A_IMG)

run: $(BUILD)/bootloader.elf
> @echo "[run] QEMU $(QEMU_MACHINE) - quitter avec Ctrl-A puis X"
> $(QEMU) -M $(QEMU_MACHINE) -nographic -kernel $<

run-slota: $(BUILD)/bootloader.elf $(SLOT_A_IMG)
> @echo "[run] QEMU + image Slot A - quitter avec Ctrl-A puis X"
> $(QEMU) -M $(QEMU_MACHINE) -nographic -kernel $< -device loader,file=$(SLOT_A_IMG),addr=$(SLOT_A_ADDR)

check: $(BUILD)/bootloader.elf
> @out=$$(timeout -k 1 3 $(QEMU) -M $(QEMU_MACHINE) -display none -serial stdio -monitor none -kernel $< </dev/null 2>&1 || true); echo "$$out"; ok=1; for p in "[BOOTLOADER v$(VERSION)] System Initialized" "CRC32 self-test: PASS" "SysTick self-test: PASS" "[SLOT A] EMPTY" "[BOOT] No valid slot"; do echo "$$out" | grep -qF "$$p" || { echo "MISSING: $$p"; ok=0; }; done; if [ "$$ok" = 1 ]; then echo "CHECK PASS"; else echo "CHECK FAIL"; exit 1; fi

check-slota: $(BUILD)/bootloader.elf $(SLOT_A_IMG)
> @out=$$(timeout -k 1 3 $(QEMU) -M $(QEMU_MACHINE) -display none -serial stdio -monitor none -kernel $< -device loader,file=$(SLOT_A_IMG),addr=$(SLOT_A_ADDR) </dev/null 2>&1 || true); echo "$$out"; ok=1; for p in "[SLOT A] VALID" "[SLOT B] EMPTY" "[BOOT] Selected: Slot A"; do echo "$$out" | grep -qF "$$p" || { echo "MISSING: $$p"; ok=0; }; done; if [ "$$ok" = 1 ]; then echo "CHECK-SLOTA PASS"; else echo "CHECK-SLOTA FAIL"; exit 1; fi

clean:
> rm -rf $(BUILD)

distclean: clean
> rm -rf $(REL)

release: all
> rm -rf $(STAGE)
> mkdir -p $(STAGE)/.claude $(REL)
> cp -r bootloader $(STAGE)/bootloader
> cp -r tools $(STAGE)/tools
> cp .claude/ARCHITECTURE.md $(STAGE)/.claude/ARCHITECTURE.md
> cp Makefile README.md .gitignore deploy_from_archive.sh $(STAGE)/
> cp $(BUILD)/bootloader.bin $(STAGE)/bootloader.bin
> { echo "bootloader-version: $(VERSION)"; echo "target: QEMU netduinoplus2 (STM32F405, Cortex-M4)"; echo "build-date-utc: $$(date -u +%Y-%m-%dT%H:%M:%SZ)"; echo "toolchain: $$($(CC) --version | head -n 1)"; echo "contents: sources, tools, bootloader.bin, deploy_from_archive.sh"; } > $(STAGE)/VERSION.txt
> rm -f $(ARCHIVE)
> if command -v zip >/dev/null 2>&1; then cd $(STAGE) && zip -r -q $(CURDIR)/$(ARCHIVE) . ; else cd $(STAGE) && $(PYTHON) -m zipfile -c $(CURDIR)/$(ARCHIVE) .claude .gitignore Makefile README.md VERSION.txt bootloader.bin bootloader tools deploy_from_archive.sh ; fi
> @echo "[release] $(ARCHIVE) cree"

-include $(OBJS:.o=.d)

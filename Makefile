# Makefile - Automotive Bootloader, Milestone 1 (v0.1.0-m1)
.RECIPEPREFIX = >

VERSION      := 0.1.0-m1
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

WERROR       ?= -Werror

SRCS         := bootloader/src/startup.c bootloader/src/uart.c bootloader/src/main.c
OBJS         := $(patsubst bootloader/src/%.c,$(BUILD)/%.o,$(SRCS))
LDSCRIPT     := bootloader/linker/bootloader.ld

CPUFLAGS     := -mcpu=cortex-m4 -mthumb -mfloat-abi=soft
CFLAGS       := $(CPUFLAGS) -std=c11 -Os -g3 -Wall -Wextra $(WERROR) \
                -ffreestanding -fno-builtin -fno-tree-loop-distribute-patterns \
                -ffunction-sections -fdata-sections -MMD -MP \
                -Ibootloader/inc -DBL_VERSION='"$(VERSION)"'
LDFLAGS      := $(CPUFLAGS) -nostdlib -nostartfiles -T$(LDSCRIPT) \
                -Wl,--gc-sections -Wl,-Map=$(BUILD)/bootloader.map

.PHONY: all run check clean distclean release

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

run: $(BUILD)/bootloader.elf
> @echo "[run] QEMU $(QEMU_MACHINE) - quitter avec Ctrl-A puis X"
> $(QEMU) -M $(QEMU_MACHINE) -nographic -kernel $<

check: $(BUILD)/bootloader.elf
> @out=$$(timeout 3 $(QEMU) -M $(QEMU_MACHINE) -nographic -kernel $< 2>&1 || true); echo "$$out"; if echo "$$out" | grep -qF "[BOOTLOADER v$(VERSION)] System Initialized"; then echo "CHECK PASS"; else echo "CHECK FAIL"; exit 1; fi

clean:
> rm -rf $(BUILD)

distclean: clean
> rm -rf $(REL)

release: all
> rm -rf $(STAGE)
> mkdir -p $(STAGE)/.claude $(REL)
> cp -r bootloader $(STAGE)/bootloader
> cp .claude/ARCHITECTURE.md $(STAGE)/.claude/ARCHITECTURE.md
> cp Makefile README.md .gitignore deploy_from_archive.sh $(STAGE)/
> cp $(BUILD)/bootloader.bin $(STAGE)/bootloader.bin
> { echo "bootloader-version: $(VERSION)"; echo "target: QEMU netduinoplus2 (STM32F405, Cortex-M4)"; echo "build-date-utc: $$(date -u +%Y-%m-%dT%H:%M:%SZ)"; echo "toolchain: $$($(CC) --version | head -n 1)"; echo "contents: sources, bootloader.bin, deploy_from_archive.sh"; } > $(STAGE)/VERSION.txt
> rm -f $(ARCHIVE)
> if command -v zip >/dev/null 2>&1; then cd $(STAGE) && zip -r -q $(CURDIR)/$(ARCHIVE) . ; else cd $(STAGE) && python3 -m zipfile -c $(CURDIR)/$(ARCHIVE) .claude .gitignore Makefile README.md VERSION.txt bootloader.bin bootloader deploy_from_archive.sh ; fi
> @echo "[release] $(ARCHIVE) cree"

-include $(OBJS:.o=.d)

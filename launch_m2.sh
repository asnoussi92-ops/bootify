#!/usr/bin/env bash
# =============================================================================
# bootstrap_m2.sh - Milestone 2 (v0.2.0-m2)
# Memory map, CRC32, SysTick timebase, Shared Config, Slot validation
# Usage : cd auto-bootloader-cortexm && bash ../bootstrap_m2.sh
# =============================================================================
set -euo pipefail

VERSION="0.2.0-m2"
OLD_VERSION="0.1.0-m1"
BRANCH_FEAT="feat/m2-integrity-boot-select"

log() { printf '[bootstrap-m2] %s\n' "$*"; }
die() { printf '[bootstrap-m2] ERREUR: %s\n' "$*" >&2; exit 1; }

git_commit() {
    if git config user.name >/dev/null 2>&1 && git config user.email >/dev/null 2>&1; then
        git commit "$@"
    else
        git -c user.name="Bootstrap Script" -c user.email="bootstrap@example.invalid" commit "$@"
    fi
}

# ---- Pre-requis --------------------------------------------------------------
[ -f Makefile ] && [ -f .claude/ARCHITECTURE.md ] && [ -d bootloader/src ] \
    || die "lance ce script depuis la racine du depot (auto-bootloader-cortexm/)"
git rev-parse --git-dir >/dev/null 2>&1 || die "depot Git introuvable"
git diff --quiet && git diff --cached --quiet \
    || die "arbre de travail non propre : committe ou stash d'abord"
for cmd in make arm-none-eabi-gcc arm-none-eabi-objcopy arm-none-eabi-size python3; do
    command -v "$cmd" >/dev/null 2>&1 || die "outil manquant : $cmd"
done
git rev-parse --verify "$BRANCH_FEAT" >/dev/null 2>&1 && die "la branche $BRANCH_FEAT existe deja"

log "Creation de la branche $BRANCH_FEAT..."
git checkout -q -b "$BRANCH_FEAT"
mkdir -p tools

# =============================================================================
# bootloader/inc/bl_memory_map.h
# =============================================================================
cat > bootloader/inc/bl_memory_map.h <<'__EOF_MEMMAP__'
/* bl_memory_map.h - Global Flash/RAM memory map (see .claude/ARCHITECTURE.md) */
#ifndef BL_MEMORY_MAP_H
#define BL_MEMORY_MAP_H

#include <stdint.h>

/* Flash (STM32F405: 0x08000000, aliased at 0x00000000) */
#define BL_FLASH_BASE      (0x08000000UL)
#define BL_FLASH_SIZE      (0x00008000UL)   /* 32 KB  */

#define SHARED_CFG_BASE    (0x08008000UL)
#define SHARED_CFG_SIZE    (0x00004000UL)   /* 16 KB  */

#define SLOT_A_BASE        (0x0800C000UL)
#define SLOT_A_SIZE        (0x00038000UL)   /* 224 KB */

#define SLOT_B_BASE        (0x08044000UL)
#define SLOT_B_SIZE        (0x00038000UL)   /* 224 KB */

/* SRAM */
#define BL_RAM_BASE        (0x20000000UL)
#define BL_RAM_SIZE        (0x00008000UL)   /* 32 KB  */
#define APP_RAM_BASE       (0x20008000UL)
#define APP_RAM_SIZE       (0x00018000UL)   /* 96 KB  */

#endif /* BL_MEMORY_MAP_H */
__EOF_MEMMAP__

# =============================================================================
# crc32
# =============================================================================
cat > bootloader/inc/crc32.h <<'__EOF_CRC_H__'
/* crc32.h - CRC-32 (IEEE 802.3, reflected, poly 0xEDB88320), table-less */
#ifndef CRC32_H
#define CRC32_H

#include <stdint.h>
#include <stddef.h>

#define CRC32_INIT   (0xFFFFFFFFUL)
#define CRC32_XOROUT (0xFFFFFFFFUL)

/* Raw update (no init, no final XOR): allows incremental computation. */
uint32_t Crc32_Update(uint32_t crc, const uint8_t *data, uint32_t len);

/* One-shot CRC-32. Check value: "123456789" -> 0xCBF43926. */
uint32_t Crc32_Compute(const uint8_t *data, uint32_t len);

#endif /* CRC32_H */
__EOF_CRC_H__

cat > bootloader/src/crc32.c <<'__EOF_CRC_C__'
/* crc32.c - Bitwise CRC-32, no lookup table (small footprint) */
#include <stdint.h>
#include <stddef.h>
#include "crc32.h"

#define CRC32_POLY (0xEDB88320UL)

uint32_t Crc32_Update(uint32_t crc, const uint8_t *data, uint32_t len)
{
    uint32_t i;
    uint32_t bit;
    uint32_t mask;

    if (data != NULL)
    {
        for (i = 0U; i < len; i++)
        {
            crc ^= (uint32_t)data[i];
            for (bit = 0U; bit < 8U; bit++)
            {
                mask = (uint32_t)0U - (crc & 1U);
                crc = (crc >> 1) ^ (CRC32_POLY & mask);
            }
        }
    }

    return crc;
}

uint32_t Crc32_Compute(const uint8_t *data, uint32_t len)
{
    return Crc32_Update(CRC32_INIT, data, len) ^ CRC32_XOROUT;
}
__EOF_CRC_C__

# =============================================================================
# timebase (SysTick 1 ms)
# =============================================================================
cat > bootloader/inc/timebase.h <<'__EOF_TB_H__'
/* timebase.h - 1 ms system tick based on SysTick */
#ifndef TIMEBASE_H
#define TIMEBASE_H

#include <stdint.h>

/* Core clock assumed for the tick reload value (HSI, no PLL). */
#define TIMEBASE_CORE_HZ (16000000UL)

void     Timebase_Init(void);
uint32_t Timebase_GetMs(void);   /* ms since Timebase_Init(), wraps at 2^32 */

#endif /* TIMEBASE_H */
__EOF_TB_H__

cat > bootloader/src/timebase.c <<'__EOF_TB_C__'
/* timebase.c - SysTick driven millisecond counter */
#include <stdint.h>
#include "timebase.h"

#define REG32(addr)        (*(volatile uint32_t *)(addr))

#define SYST_CSR           REG32(0xE000E010UL)
#define SYST_RVR           REG32(0xE000E014UL)
#define SYST_CVR           REG32(0xE000E018UL)

#define SYST_CSR_ENABLE    (1UL << 0)
#define SYST_CSR_TICKINT   (1UL << 1)
#define SYST_CSR_CLKSOURCE (1UL << 2)

static volatile uint32_t g_tick_ms = 0U;

/* Strong definition: overrides the weak alias in startup.c */
void SysTick_Handler(void)
{
    g_tick_ms++;
}

void Timebase_Init(void)
{
    g_tick_ms = 0U;
    SYST_CSR = 0U;
    SYST_RVR = (TIMEBASE_CORE_HZ / 1000UL) - 1UL;
    SYST_CVR = 0U;
    SYST_CSR = SYST_CSR_CLKSOURCE | SYST_CSR_TICKINT | SYST_CSR_ENABLE;
}

uint32_t Timebase_GetMs(void)
{
    return g_tick_ms;
}
__EOF_TB_C__

# =============================================================================
# log helpers
# =============================================================================
cat > bootloader/inc/log.h <<'__EOF_LOG_H__'
/* log.h - Number formatting on top of the UART driver */
#ifndef LOG_H
#define LOG_H

#include <stdint.h>

void Log_Hex32(uint32_t value);   /* 8 uppercase hex digits, no prefix */
void Log_Dec(uint32_t value);     /* unsigned decimal */

#endif /* LOG_H */
__EOF_LOG_H__

cat > bootloader/src/log.c <<'__EOF_LOG_C__'
/* log.c - Hex / decimal output helpers */
#include <stdint.h>
#include "log.h"
#include "uart.h"

static const char g_hex_digits[16] =
{
    '0', '1', '2', '3', '4', '5', '6', '7',
    '8', '9', 'A', 'B', 'C', 'D', 'E', 'F'
};

void Log_Hex32(uint32_t value)
{
    uint32_t i;
    uint32_t nibble;

    for (i = 0U; i < 8U; i++)
    {
        nibble = (value >> (28U - (4U * i))) & 0xFU;
        Uart_PutChar(g_hex_digits[nibble]);
    }
}

void Log_Dec(uint32_t value)
{
    char buf[10];
    uint32_t n = 0U;

    do
    {
        buf[n] = (char)('0' + (char)(value % 10U));
        value /= 10U;
        n++;
    } while (value != 0U);

    while (n > 0U)
    {
        n--;
        Uart_PutChar(buf[n]);
    }
}
__EOF_LOG_C__

# =============================================================================
# shared_cfg
# =============================================================================
cat > bootloader/inc/shared_cfg.h <<'__EOF_SCFG_H__'
/* shared_cfg.h - Shared configuration block (Bootloader <-> Application) */
#ifndef SHARED_CFG_H
#define SHARED_CFG_H

#include <stdint.h>
#include <stddef.h>

#define SHARED_CFG_MAGIC      (0x53434647UL)   /* 'SCFG' */
#define SHARED_CFG_LAYOUT_VER (1UL)

#define SHARED_CFG_SLOT_A     (0UL)
#define SHARED_CFG_SLOT_B     (1UL)

/* 32 bytes, located at SHARED_CFG_BASE. crc32 covers all preceding fields. */
typedef struct
{
    uint32_t magic;
    uint32_t layout_version;
    uint32_t active_slot;      /* SHARED_CFG_SLOT_A or SHARED_CFG_SLOT_B */
    uint32_t boot_count;
    uint32_t flags;
    uint32_t reserved[2];
    uint32_t crc32;
} SharedCfg_t;

/* Reads and validates the block in Flash.
 * Returns 1U if valid. Returns 0U if invalid; *cfg then holds the defaults
 * (active slot A, boot_count 0, flags 0). */
uint8_t SharedCfg_Load(SharedCfg_t *cfg);

#endif /* SHARED_CFG_H */
__EOF_SCFG_H__

cat > bootloader/src/shared_cfg.c <<'__EOF_SCFG_C__'
/* shared_cfg.c - Read and validate the shared configuration block */
#include <stdint.h>
#include <stddef.h>
#include "shared_cfg.h"
#include "bl_memory_map.h"
#include "crc32.h"

static void prv_set_defaults(SharedCfg_t *cfg)
{
    cfg->magic          = SHARED_CFG_MAGIC;
    cfg->layout_version = SHARED_CFG_LAYOUT_VER;
    cfg->active_slot    = SHARED_CFG_SLOT_A;
    cfg->boot_count     = 0U;
    cfg->flags          = 0U;
    cfg->reserved[0]    = 0U;
    cfg->reserved[1]    = 0U;
    cfg->crc32          = 0U;
}

uint8_t SharedCfg_Load(SharedCfg_t *cfg)
{
    const volatile uint32_t *p = (const volatile uint32_t *)SHARED_CFG_BASE;
    uint8_t  valid = 0U;
    uint32_t crc;

    if (cfg == NULL)
    {
        return 0U;
    }

    cfg->magic          = p[0];
    cfg->layout_version = p[1];
    cfg->active_slot    = p[2];
    cfg->boot_count     = p[3];
    cfg->flags          = p[4];
    cfg->reserved[0]    = p[5];
    cfg->reserved[1]    = p[6];
    cfg->crc32          = p[7];

    crc = Crc32_Compute((const uint8_t *)cfg, (uint32_t)offsetof(SharedCfg_t, crc32));

    if ((cfg->magic == SHARED_CFG_MAGIC) &&
        (cfg->layout_version == SHARED_CFG_LAYOUT_VER) &&
        (cfg->active_slot <= SHARED_CFG_SLOT_B) &&
        (cfg->crc32 == crc))
    {
        valid = 1U;
    }
    else
    {
        prv_set_defaults(cfg);
    }

    return valid;
}
__EOF_SCFG_C__

# =============================================================================
# slot (image header + validation)
# =============================================================================
cat > bootloader/inc/slot.h <<'__EOF_SLOT_H__'
/* slot.h - Application image header and slot validation */
#ifndef SLOT_H
#define SLOT_H

#include <stdint.h>
#include <stddef.h>

#define IMG_MAGIC     (0x31474D49UL)   /* 'IMG1' */
#define IMG_HDR_VER   (1UL)
#define IMG_HDR_SIZE  (32UL)

/* 32 bytes at the start of each slot; the payload follows immediately.
 * header_crc32 covers all preceding fields. entry_point has bit0 set (Thumb). */
typedef struct
{
    uint32_t magic;
    uint32_t header_version;
    uint32_t payload_size;
    uint32_t payload_crc32;
    uint32_t entry_point;
    uint32_t sw_version;
    uint32_t reserved;
    uint32_t header_crc32;
} ImgHeader_t;

typedef enum
{
    SLOT_OK = 0,
    SLOT_EMPTY,
    SLOT_BAD_HEADER_CRC,
    SLOT_BAD_SIZE,
    SLOT_BAD_ENTRY,
    SLOT_BAD_PAYLOAD_CRC
} SlotStatus_t;

/* Validates the image stored in the slot [base, base+size). hdr is always filled. */
SlotStatus_t Slot_Validate(uint32_t base, uint32_t size, ImgHeader_t *hdr);

const char *Slot_StatusName(SlotStatus_t status);

#endif /* SLOT_H */
__EOF_SLOT_H__

cat > bootloader/src/slot.c <<'__EOF_SLOT_C__'
/* slot.c - Image header parsing and integrity checks */
#include <stdint.h>
#include <stddef.h>
#include "slot.h"
#include "crc32.h"

SlotStatus_t Slot_Validate(uint32_t base, uint32_t size, ImgHeader_t *hdr)
{
    const volatile uint32_t *p = (const volatile uint32_t *)base;
    SlotStatus_t status;
    uint32_t payload_start;
    uint32_t entry;
    uint32_t crc;

    if (hdr == NULL)
    {
        return SLOT_EMPTY;
    }

    hdr->magic          = p[0];
    hdr->header_version = p[1];
    hdr->payload_size   = p[2];
    hdr->payload_crc32  = p[3];
    hdr->entry_point    = p[4];
    hdr->sw_version     = p[5];
    hdr->reserved       = p[6];
    hdr->header_crc32   = p[7];

    payload_start = base + (uint32_t)IMG_HDR_SIZE;
    entry         = hdr->entry_point & ~1UL;

    if (hdr->magic != IMG_MAGIC)
    {
        status = SLOT_EMPTY;
    }
    else if ((hdr->header_version != IMG_HDR_VER) ||
             (hdr->header_crc32 !=
              Crc32_Compute((const uint8_t *)hdr, (uint32_t)offsetof(ImgHeader_t, header_crc32))))
    {
        status = SLOT_BAD_HEADER_CRC;
    }
    else if ((hdr->payload_size == 0U) ||
             (hdr->payload_size > (size - (uint32_t)IMG_HDR_SIZE)))
    {
        status = SLOT_BAD_SIZE;
    }
    else if (((hdr->entry_point & 1UL) == 0U) ||
             (entry < payload_start) ||
             (entry >= (payload_start + hdr->payload_size)))
    {
        status = SLOT_BAD_ENTRY;
    }
    else
    {
        crc = Crc32_Compute((const uint8_t *)(uintptr_t)payload_start, hdr->payload_size);
        status = (crc == hdr->payload_crc32) ? SLOT_OK : SLOT_BAD_PAYLOAD_CRC;
    }

    return status;
}

const char *Slot_StatusName(SlotStatus_t status)
{
    const char *name;

    switch (status)
    {
        case SLOT_OK:              name = "VALID";               break;
        case SLOT_EMPTY:           name = "EMPTY (no image)";    break;
        case SLOT_BAD_HEADER_CRC:  name = "INVALID (header)";    break;
        case SLOT_BAD_SIZE:        name = "INVALID (size)";      break;
        case SLOT_BAD_ENTRY:       name = "INVALID (entry)";     break;
        case SLOT_BAD_PAYLOAD_CRC: name = "INVALID (payload CRC)"; break;
        default:                   name = "UNKNOWN";             break;
    }

    return name;
}
__EOF_SLOT_C__

# =============================================================================
# main.c
# =============================================================================
cat > bootloader/src/main.c <<'__EOF_MAIN__'
/* main.c - Milestone 2: self-tests, shared config, slot validation, selection */
#include <stdint.h>
#include <stddef.h>
#include "bl_memory_map.h"
#include "uart.h"
#include "log.h"
#include "crc32.h"
#include "timebase.h"
#include "shared_cfg.h"
#include "slot.h"

#ifndef BL_VERSION
#define BL_VERSION "0.2.0-m2"
#endif

#define SLOT_COUNT           (2U)
#define SELFTEST_TICKS_MS    (5U)
#define SELFTEST_SPIN_LIMIT  (4000000UL)

static const char g_slot_letter[SLOT_COUNT] = { 'A', 'B' };

static uint8_t prv_selftest_crc(void)
{
    static const uint8_t vec[9] = { '1', '2', '3', '4', '5', '6', '7', '8', '9' };

    return (Crc32_Compute(vec, 9U) == 0xCBF43926UL) ? 1U : 0U;
}

/* Bounded wait: the tick must reach SELFTEST_TICKS_MS before the spin budget ends. */
static uint8_t prv_selftest_systick(void)
{
    uint32_t spin = SELFTEST_SPIN_LIMIT;
    uint8_t  ok   = 0U;

    while ((spin > 0U) && (ok == 0U))
    {
        if (Timebase_GetMs() >= SELFTEST_TICKS_MS)
        {
            ok = 1U;
        }
        spin--;
    }

    return ok;
}

static void prv_print_slot(uint32_t idx, SlotStatus_t st, const ImgHeader_t *h)
{
    Uart_PutString("[SLOT ");
    Uart_PutChar(g_slot_letter[idx]);
    Uart_PutString("] ");
    Uart_PutString(Slot_StatusName(st));

    if (st == SLOT_OK)
    {
        Uart_PutString(" size=");
        Log_Dec(h->payload_size);
        Uart_PutString(" crc=0x");
        Log_Hex32(h->payload_crc32);
        Uart_PutString(" entry=0x");
        Log_Hex32(h->entry_point);
        Uart_PutString(" sw_ver=");
        Log_Dec(h->sw_version);
    }
    Uart_PutString("\n");
}

/* Preferred slot first, then the other one. Returns slot index or -1. */
static int32_t prv_select_slot(uint32_t preferred, const SlotStatus_t st[SLOT_COUNT])
{
    int32_t  sel   = -1;
    uint32_t other = (preferred == 0U) ? 1U : 0U;

    if (st[preferred] == SLOT_OK)
    {
        sel = (int32_t)preferred;
    }
    else if (st[other] == SLOT_OK)
    {
        sel = (int32_t)other;
    }
    else
    {
        sel = -1;
    }

    return sel;
}

int main(void)
{
    SharedCfg_t  cfg;
    ImgHeader_t  hdr[SLOT_COUNT];
    SlotStatus_t st[SLOT_COUNT];
    uint8_t      cfg_valid;
    int32_t      sel;

    Uart_Init(UART_BAUDRATE);
    Timebase_Init();

    Uart_PutString("\n[BOOTLOADER v" BL_VERSION "] System Initialized...\n");

    Uart_PutString("[SELFTEST] CRC32 self-test: ");
    Uart_PutString((prv_selftest_crc() == 1U) ? "PASS\n" : "FAIL\n");

    Uart_PutString("[SELFTEST] SysTick self-test: ");
    Uart_PutString((prv_selftest_systick() == 1U) ? "PASS\n" : "FAIL\n");

    cfg_valid = SharedCfg_Load(&cfg);
    if (cfg_valid == 1U)
    {
        Uart_PutString("[CFG] Shared config VALID, active slot ");
        Uart_PutChar(g_slot_letter[cfg.active_slot]);
        Uart_PutString(", boot_count=");
        Log_Dec(cfg.boot_count);
        Uart_PutString("\n");
    }
    else
    {
        Uart_PutString("[CFG] Shared config INVALID - using defaults (active slot A)\n");
    }

    st[0] = Slot_Validate(SLOT_A_BASE, SLOT_A_SIZE, &hdr[0]);
    st[1] = Slot_Validate(SLOT_B_BASE, SLOT_B_SIZE, &hdr[1]);
    prv_print_slot(0U, st[0], &hdr[0]);
    prv_print_slot(1U, st[1], &hdr[1]);

    sel = prv_select_slot(cfg.active_slot, st);
    if (sel < 0)
    {
        Uart_PutString("[BOOT] No valid slot - staying in bootloader\n");
    }
    else
    {
        Uart_PutString("[BOOT] Selected: Slot ");
        Uart_PutChar(g_slot_letter[(uint32_t)sel]);
        if ((uint32_t)sel != cfg.active_slot)
        {
            Uart_PutString(" (fallback)");
        }
        Uart_PutString("\n[BOOT] Application jump not implemented yet (M3)\n");
    }

    for (;;)
    {
        __asm__ volatile ("wfi");
    }
}
__EOF_MAIN__

# =============================================================================
# tools/mkimage.py
# =============================================================================
cat > tools/mkimage.py <<'__EOF_MKIMAGE__'
#!/usr/bin/env python3
"""mkimage.py - Build an application image (32-byte header + payload).

Usage:
  mkimage.py OUT BASE                      # built-in test payload (valid vector + 'b .')
  mkimage.py OUT BASE PAYLOAD [ENTRY_OFF]  # payload file, entry = BASE+32+ENTRY_OFF (Thumb)
"""
import struct
import sys
import zlib

HDR_SIZE = 32
MAGIC = 0x31474D49  # 'IMG1'
HDR_VER = 1
APP_STACK_TOP = 0x20020000


def crc32(data: bytes) -> int:
    return zlib.crc32(data) & 0xFFFFFFFF


def main(argv) -> int:
    if len(argv) < 3:
        print(__doc__)
        return 2

    out = argv[1]
    base = int(argv[2], 0)

    if len(argv) >= 4:
        with open(argv[3], "rb") as f:
            payload = f.read()
        entry_off = int(argv[4], 0) if len(argv) >= 5 else 0
    else:
        entry_off = 8
        payload = struct.pack("<2I", APP_STACK_TOP, (base + HDR_SIZE + 8) | 1)
        payload += b"\xFE\xE7\xFE\xE7"  # Thumb 'b .' x2

    entry = (base + HDR_SIZE + entry_off) | 1
    head = struct.pack("<7I", MAGIC, HDR_VER, len(payload), crc32(payload), entry, 1, 0)
    head += struct.pack("<I", crc32(head))
    assert len(head) == HDR_SIZE

    with open(out, "wb") as f:
        f.write(head + payload)

    print("mkimage: %s (%d bytes, payload crc 0x%08X, entry 0x%08X)"
          % (out, HDR_SIZE + len(payload), crc32(payload), entry))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
__EOF_MKIMAGE__
chmod +x tools/mkimage.py

# =============================================================================
# Makefile (RECIPEPREFIX '>')
# =============================================================================
cat > Makefile <<'__EOF_MAKEFILE__'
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
> @out=$$(timeout 3 $(QEMU) -M $(QEMU_MACHINE) -nographic -kernel $< 2>&1 || true); echo "$$out"; ok=1; for p in "[BOOTLOADER v$(VERSION)] System Initialized" "CRC32 self-test: PASS" "SysTick self-test: PASS" "[SLOT A] EMPTY" "[BOOT] No valid slot"; do echo "$$out" | grep -qF "$$p" || { echo "MISSING: $$p"; ok=0; }; done; if [ "$$ok" = 1 ]; then echo "CHECK PASS"; else echo "CHECK FAIL"; exit 1; fi

check-slota: $(BUILD)/bootloader.elf $(SLOT_A_IMG)
> @out=$$(timeout 3 $(QEMU) -M $(QEMU_MACHINE) -nographic -kernel $< -device loader,file=$(SLOT_A_IMG),addr=$(SLOT_A_ADDR) 2>&1 || true); echo "$$out"; ok=1; for p in "[SLOT A] VALID" "[SLOT B] EMPTY" "[BOOT] Selected: Slot A"; do echo "$$out" | grep -qF "$$p" || { echo "MISSING: $$p"; ok=0; }; done; if [ "$$ok" = 1 ]; then echo "CHECK-SLOTA PASS"; else echo "CHECK-SLOTA FAIL"; exit 1; fi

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
__EOF_MAKEFILE__

# =============================================================================
# deploy_from_archive.sh : bump de version
# =============================================================================
sed -i.bak "s/${OLD_VERSION}/${VERSION}/g" deploy_from_archive.sh && rm -f deploy_from_archive.sh.bak
chmod +x deploy_from_archive.sh

# =============================================================================
# README.md
# =============================================================================
cat > README.md <<'__EOF_README__'
# Auto Bootloader Cortex-M

Bootloader automobile ecrit *from scratch* en C11 embarque (acces registres directs,
sans HAL, sans allocation dynamique), cible **ARM Cortex-M4** emulee sous **QEMU**
(`netduinoplus2`, SoC STM32F405).

## Milestones

- **M1 - v0.1.0-m1** : demarrage bare-metal, vecteurs, driver USART1, banniere.
- **M2 - v0.2.0-m2** : memory map, CRC-32, base de temps SysTick 1 ms, bloc Shared Config
  (a `0x08008000`), en-tete d'image applicative, validation des Slots A/B et selection
  du slot (slot actif puis repli). Le saut vers l'application est prevu en M3.

La cartographie memoire et les regles de codage sont dans `.claude/ARCHITECTURE.md`.

## Prerequis

- `arm-none-eabi-gcc` (+ `objcopy`, `size`), `make` (>= 3.82), `qemu-system-arm`
- `python3` (generation de l'image de test, et archive si `zip` est absent), `zip`, `git`

Exemple Debian/Ubuntu :

    sudo apt install gcc-arm-none-eabi binutils-arm-none-eabi make qemu-system-arm zip python3 git

## Commandes

    make all          # build/bootloader.elf + build/bootloader.bin
    make run          # QEMU sans application (Slots vides) ; Ctrl-A puis X pour quitter
    make run-slota    # QEMU avec une image de test chargee en Slot A
    make check        # test automatique : Slots vides
    make check-slota  # test automatique : Slot A valide selectionne
    make release      # releases/bootloader-v0.2.0-m2.zip
    make clean        # supprime build/
    make distclean    # supprime build/ et releases/

Sortie attendue de `make run-slota` (extrait) :

    [BOOTLOADER v0.2.0-m2] System Initialized...
    [SELFTEST] CRC32 self-test: PASS
    [SELFTEST] SysTick self-test: PASS
    [CFG] Shared config INVALID - using defaults (active slot A)
    [SLOT A] VALID size=12 crc=0x... entry=0x0800C029 sw_ver=1
    [SLOT B] EMPTY (no image)
    [BOOT] Selected: Slot A

## Release et deploiement

    ./deploy_from_archive.sh bootloader-v0.2.0-m2.zip mon-dossier
    # NO_RUN=1 ./deploy_from_archive.sh ...   pour ne pas lancer QEMU
__EOF_README__

# =============================================================================
# ARCHITECTURE.md : mise a jour
# =============================================================================
sed -i.bak "s/\*\*v${OLD_VERSION}\*\*/**v${VERSION}**/; s/(Milestone 1 - Bare-Metal Boot \& UART Hello World)/(Milestone 2 - Integrity \& Boot Selection)/" .claude/ARCHITECTURE.md \
    && rm -f .claude/ARCHITECTURE.md.bak

cat >> .claude/ARCHITECTURE.md <<'__EOF_ARCH_M2__'
| M2        | v0.2.0-m2  | livre  | memory map, CRC-32, SysTick, Shared Config, validation Slots A/B, selection |

## 10. Formats de donnees (M2)

Tous les champs sont des `uint32_t` little-endian ; aucune zone de padding.

Shared Config (32 octets a `0x08008000`) :

| Offset | Champ            | Valeur / role                                   |
|--------|------------------|-------------------------------------------------|
| 0x00   | `magic`          | `0x53434647` ('SCFG')                           |
| 0x04   | `layout_version` | 1                                               |
| 0x08   | `active_slot`    | 0 = Slot A, 1 = Slot B                          |
| 0x0C   | `boot_count`     | compteur de demarrages                          |
| 0x10   | `flags`          | reserve                                         |
| 0x14   | `reserved[2]`    | 0                                               |
| 0x1C   | `crc32`          | CRC-32 des 28 octets precedents                 |

En-tete d'image (32 octets au debut de chaque slot, payload juste apres) :

| Offset | Champ            | Valeur / role                                   |
|--------|------------------|-------------------------------------------------|
| 0x00   | `magic`          | `0x31474D49` ('IMG1')                           |
| 0x04   | `header_version` | 1                                               |
| 0x08   | `payload_size`   | octets, > 0 et <= taille du slot - 32           |
| 0x0C   | `payload_crc32`  | CRC-32 du payload                               |
| 0x10   | `entry_point`    | adresse absolue dans le payload, bit0 = 1 (Thumb) |
| 0x14   | `sw_version`     | version applicative                             |
| 0x18   | `reserved`       | 0                                               |
| 0x1C   | `header_crc32`   | CRC-32 des 28 octets precedents                 |

CRC-32 : IEEE 802.3 (poly `0xEDB88320`, init/xorout `0xFFFFFFFF`), valeur de
controle `"123456789"` = `0xCBF43926`. Python : `zlib.crc32`.

## 11. Politique de selection du slot (M2)

1. Slot prefere = `active_slot` de la Shared Config (A si config invalide).
2. Si le slot prefere est valide, il est selectionne.
3. Sinon, repli sur l'autre slot s'il est valide.
4. Sinon, le bootloader reste actif (aucun saut).

Le saut effectif (VTOR, MSP, branchement) est prevu en M3. L'attente TX de
l'UART reste non bornee jusqu'en M3 (regle n°6 appliquee a SysTick uniquement).
__EOF_ARCH_M2__

# =============================================================================
# Build, release, commit
# =============================================================================
log "make all..."
make clean >/dev/null 2>&1 || true
make all
log "make release..."
make release

git add .
git_commit -q -m "feat(m2): memory map, crc32, systick timebase, shared config and slot validation (v0.2.0-m2)"

log "Termine."
log "  Branche : $(git rev-parse --abbrev-ref HEAD)"
log "  Archive : releases/bootloader-v${VERSION}.zip"
log "Tests   : make check && make check-slota   (ou make run-slota)"

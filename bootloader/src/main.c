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

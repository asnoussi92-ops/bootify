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

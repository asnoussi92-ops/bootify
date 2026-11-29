/* startup.c - Minimal Cortex-M4 vector table and reset sequence */
#include <stdint.h>
#include <stddef.h>

/* Linker-provided symbols (declared as incomplete arrays on purpose) */
extern uint32_t _estack[];
extern uint32_t _sidata[];
extern uint32_t _sdata[];
extern uint32_t _edata[];
extern uint32_t _sbss[];
extern uint32_t _ebss[];

extern int main(void);

#define SCB_VTOR      (*(volatile uint32_t *)0xE000ED08UL)
#define BL_FLASH_BASE (0x08000000UL)

typedef void (*isr_t)(void);

void Reset_Handler(void);
void Default_Handler(void);

void NMI_Handler(void)        __attribute__((weak, alias("Default_Handler")));
void HardFault_Handler(void)  __attribute__((weak, alias("Default_Handler")));
void MemManage_Handler(void)  __attribute__((weak, alias("Default_Handler")));
void BusFault_Handler(void)   __attribute__((weak, alias("Default_Handler")));
void UsageFault_Handler(void) __attribute__((weak, alias("Default_Handler")));
void SVC_Handler(void)        __attribute__((weak, alias("Default_Handler")));
void DebugMon_Handler(void)   __attribute__((weak, alias("Default_Handler")));
void PendSV_Handler(void)     __attribute__((weak, alias("Default_Handler")));
void SysTick_Handler(void)    __attribute__((weak, alias("Default_Handler")));

__attribute__((section(".isr_vector"), used))
const isr_t g_isr_vector[16] =
{
    (isr_t)(uintptr_t)_estack,   /*  0: initial main stack pointer */
    Reset_Handler,               /*  1: Reset                      */
    NMI_Handler,                 /*  2: NMI                        */
    HardFault_Handler,           /*  3: HardFault                  */
    MemManage_Handler,           /*  4: MemManage                  */
    BusFault_Handler,            /*  5: BusFault                   */
    UsageFault_Handler,          /*  6: UsageFault                 */
    0, 0, 0, 0,                  /*  7-10: reserved                */
    SVC_Handler,                 /* 11: SVCall                     */
    DebugMon_Handler,            /* 12: Debug monitor              */
    0,                           /* 13: reserved                   */
    PendSV_Handler,              /* 14: PendSV                     */
    SysTick_Handler              /* 15: SysTick                    */
};

void Reset_Handler(void)
{
    uint32_t *src;
    uint32_t *dst;

    /* Vector table lives in the bootloader Flash region */
    SCB_VTOR = BL_FLASH_BASE;

    /* Copy .data initial values from Flash to RAM */
    src = _sidata;
    dst = _sdata;
    while (dst < _edata)
    {
        *dst = *src;
        dst++;
        src++;
    }

    /* Zero .bss */
    dst = _sbss;
    while (dst < _ebss)
    {
        *dst = 0U;
        dst++;
    }

    (void)main();

    for (;;)
    {
        /* main() must never return */
    }
}

__attribute__((used))
void Default_Handler(void)
{
    for (;;)
    {
        /* Unexpected exception: halt */
    }
}

/* main.c - Milestone 1: bare-metal boot and UART banner */
#include <stdint.h>
#include <stddef.h>
#include "uart.h"

#ifndef BL_VERSION
#define BL_VERSION "0.1.0-m1"
#endif

int main(void)
{
    Uart_Init(UART_BAUDRATE);

    Uart_PutString("\n[BOOTLOADER v" BL_VERSION "] System Initialized...\n");

    for (;;)
    {
        __asm__ volatile ("wfi");
    }
}

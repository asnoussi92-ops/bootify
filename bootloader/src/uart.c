/* uart.c - Bare-metal USART1 driver, direct register access */
#include <stdint.h>
#include <stddef.h>
#include "uart.h"

#define REG32(addr)            (*(volatile uint32_t *)(addr))

/* RCC */
#define RCC_APB2ENR            REG32(0x40023844UL)
#define RCC_APB2ENR_USART1EN   (1UL << 4)

/* USART1 */
#define USART1_BASE            (0x40011000UL)
#define USART1_SR              REG32(USART1_BASE + 0x00UL)
#define USART1_DR              REG32(USART1_BASE + 0x04UL)
#define USART1_BRR             REG32(USART1_BASE + 0x08UL)
#define USART1_CR1             REG32(USART1_BASE + 0x0CUL)

#define USART_SR_TXE           (1UL << 7)
#define USART_CR1_RE           (1UL << 2)
#define USART_CR1_TE           (1UL << 3)
#define USART_CR1_UE           (1UL << 13)

/* HSI oscillator, no PLL, no prescaler */
#define UART_PCLK_HZ           (16000000UL)

void Uart_Init(uint32_t baudrate)
{
    uint32_t brr;

    RCC_APB2ENR |= RCC_APB2ENR_USART1EN;

    USART1_CR1 = 0U;

    /* Oversampling x16: BRR = fck / baud (rounded) */
    if (baudrate == 0U)
    {
        baudrate = UART_BAUDRATE;
    }
    brr = (uint32_t)((UART_PCLK_HZ + (baudrate / 2U)) / baudrate);
    USART1_BRR = brr;

    USART1_CR1 = USART_CR1_UE | USART_CR1_TE | USART_CR1_RE;
}

void Uart_PutChar(char c)
{
    while ((USART1_SR & USART_SR_TXE) == 0U)
    {
        /* wait for transmit data register empty */
    }
    USART1_DR = (uint32_t)(uint8_t)c;
}

void Uart_PutString(const char *str)
{
    if (str == NULL)
    {
        return;
    }

    while (*str != '\0')
    {
        if (*str == '\n')
        {
            Uart_PutChar('\r');
        }
        Uart_PutChar(*str);
        str++;
    }
}

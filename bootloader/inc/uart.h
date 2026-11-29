/* uart.h - Bare-metal USART1 driver (STM32F405 on QEMU netduinoplus2) */
#ifndef UART_H
#define UART_H

#include <stdint.h>
#include <stddef.h>

#define UART_BAUDRATE   (115200U)

/* Initialise USART1: 8N1, TX+RX enabled, given baudrate (HSI 16 MHz assumed). */
void Uart_Init(uint32_t baudrate);

/* Blocking transmit of one character. */
void Uart_PutChar(char c);

/* Blocking transmit of a NUL-terminated string ('\n' is sent as "\r\n"). */
void Uart_PutString(const char *str);

#endif /* UART_H */

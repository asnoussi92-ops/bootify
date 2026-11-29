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

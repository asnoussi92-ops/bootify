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

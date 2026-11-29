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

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

/* slot.c - Image header parsing and integrity checks */
#include <stdint.h>
#include <stddef.h>
#include "slot.h"
#include "crc32.h"

SlotStatus_t Slot_Validate(uint32_t base, uint32_t size, ImgHeader_t *hdr)
{
    const volatile uint32_t *p = (const volatile uint32_t *)base;
    SlotStatus_t status;
    uint32_t payload_start;
    uint32_t entry;
    uint32_t crc;

    if (hdr == NULL)
    {
        return SLOT_EMPTY;
    }

    hdr->magic          = p[0];
    hdr->header_version = p[1];
    hdr->payload_size   = p[2];
    hdr->payload_crc32  = p[3];
    hdr->entry_point    = p[4];
    hdr->sw_version     = p[5];
    hdr->reserved       = p[6];
    hdr->header_crc32   = p[7];

    payload_start = base + (uint32_t)IMG_HDR_SIZE;
    entry         = hdr->entry_point & ~1UL;

    if (hdr->magic != IMG_MAGIC)
    {
        status = SLOT_EMPTY;
    }
    else if ((hdr->header_version != IMG_HDR_VER) ||
             (hdr->header_crc32 !=
              Crc32_Compute((const uint8_t *)hdr, (uint32_t)offsetof(ImgHeader_t, header_crc32))))
    {
        status = SLOT_BAD_HEADER_CRC;
    }
    else if ((hdr->payload_size == 0U) ||
             (hdr->payload_size > (size - (uint32_t)IMG_HDR_SIZE)))
    {
        status = SLOT_BAD_SIZE;
    }
    else if (((hdr->entry_point & 1UL) == 0U) ||
             (entry < payload_start) ||
             (entry >= (payload_start + hdr->payload_size)))
    {
        status = SLOT_BAD_ENTRY;
    }
    else
    {
        crc = Crc32_Compute((const uint8_t *)(uintptr_t)payload_start, hdr->payload_size);
        status = (crc == hdr->payload_crc32) ? SLOT_OK : SLOT_BAD_PAYLOAD_CRC;
    }

    return status;
}

const char *Slot_StatusName(SlotStatus_t status)
{
    const char *name;

    switch (status)
    {
        case SLOT_OK:              name = "VALID";               break;
        case SLOT_EMPTY:           name = "EMPTY (no image)";    break;
        case SLOT_BAD_HEADER_CRC:  name = "INVALID (header)";    break;
        case SLOT_BAD_SIZE:        name = "INVALID (size)";      break;
        case SLOT_BAD_ENTRY:       name = "INVALID (entry)";     break;
        case SLOT_BAD_PAYLOAD_CRC: name = "INVALID (payload CRC)"; break;
        default:                   name = "UNKNOWN";             break;
    }

    return name;
}

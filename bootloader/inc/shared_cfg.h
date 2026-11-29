/* shared_cfg.h - Shared configuration block (Bootloader <-> Application) */
#ifndef SHARED_CFG_H
#define SHARED_CFG_H

#include <stdint.h>
#include <stddef.h>

#define SHARED_CFG_MAGIC      (0x53434647UL)   /* 'SCFG' */
#define SHARED_CFG_LAYOUT_VER (1UL)

#define SHARED_CFG_SLOT_A     (0UL)
#define SHARED_CFG_SLOT_B     (1UL)

/* 32 bytes, located at SHARED_CFG_BASE. crc32 covers all preceding fields. */
typedef struct
{
    uint32_t magic;
    uint32_t layout_version;
    uint32_t active_slot;      /* SHARED_CFG_SLOT_A or SHARED_CFG_SLOT_B */
    uint32_t boot_count;
    uint32_t flags;
    uint32_t reserved[2];
    uint32_t crc32;
} SharedCfg_t;

/* Reads and validates the block in Flash.
 * Returns 1U if valid. Returns 0U if invalid; *cfg then holds the defaults
 * (active slot A, boot_count 0, flags 0). */
uint8_t SharedCfg_Load(SharedCfg_t *cfg);

#endif /* SHARED_CFG_H */

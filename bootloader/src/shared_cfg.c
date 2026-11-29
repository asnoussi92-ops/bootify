/* shared_cfg.c - Read and validate the shared configuration block */
#include <stdint.h>
#include <stddef.h>
#include "shared_cfg.h"
#include "bl_memory_map.h"
#include "crc32.h"

static void prv_set_defaults(SharedCfg_t *cfg)
{
    cfg->magic          = SHARED_CFG_MAGIC;
    cfg->layout_version = SHARED_CFG_LAYOUT_VER;
    cfg->active_slot    = SHARED_CFG_SLOT_A;
    cfg->boot_count     = 0U;
    cfg->flags          = 0U;
    cfg->reserved[0]    = 0U;
    cfg->reserved[1]    = 0U;
    cfg->crc32          = 0U;
}

uint8_t SharedCfg_Load(SharedCfg_t *cfg)
{
    const volatile uint32_t *p = (const volatile uint32_t *)SHARED_CFG_BASE;
    uint8_t  valid = 0U;
    uint32_t crc;

    if (cfg == NULL)
    {
        return 0U;
    }

    cfg->magic          = p[0];
    cfg->layout_version = p[1];
    cfg->active_slot    = p[2];
    cfg->boot_count     = p[3];
    cfg->flags          = p[4];
    cfg->reserved[0]    = p[5];
    cfg->reserved[1]    = p[6];
    cfg->crc32          = p[7];

    crc = Crc32_Compute((const uint8_t *)cfg, (uint32_t)offsetof(SharedCfg_t, crc32));

    if ((cfg->magic == SHARED_CFG_MAGIC) &&
        (cfg->layout_version == SHARED_CFG_LAYOUT_VER) &&
        (cfg->active_slot <= SHARED_CFG_SLOT_B) &&
        (cfg->crc32 == crc))
    {
        valid = 1U;
    }
    else
    {
        prv_set_defaults(cfg);
    }

    return valid;
}

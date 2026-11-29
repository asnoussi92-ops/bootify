/* bl_memory_map.h - Global Flash/RAM memory map (see .claude/ARCHITECTURE.md) */
#ifndef BL_MEMORY_MAP_H
#define BL_MEMORY_MAP_H

#include <stdint.h>

/* Flash (STM32F405: 0x08000000, aliased at 0x00000000) */
#define BL_FLASH_BASE      (0x08000000UL)
#define BL_FLASH_SIZE      (0x00008000UL)   /* 32 KB  */

#define SHARED_CFG_BASE    (0x08008000UL)
#define SHARED_CFG_SIZE    (0x00004000UL)   /* 16 KB  */

#define SLOT_A_BASE        (0x0800C000UL)
#define SLOT_A_SIZE        (0x00038000UL)   /* 224 KB */

#define SLOT_B_BASE        (0x08044000UL)
#define SLOT_B_SIZE        (0x00038000UL)   /* 224 KB */

/* SRAM */
#define BL_RAM_BASE        (0x20000000UL)
#define BL_RAM_SIZE        (0x00008000UL)   /* 32 KB  */
#define APP_RAM_BASE       (0x20008000UL)
#define APP_RAM_SIZE       (0x00018000UL)   /* 96 KB  */

#endif /* BL_MEMORY_MAP_H */

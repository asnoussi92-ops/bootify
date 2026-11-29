/* ----------------------------------------------------------------------------
 * bootloader.ld - Linker script, zone Bootloader uniquement (32 KB Flash)
 * Cible : STM32F405 (QEMU netduinoplus2)
 * Flash : 0x08000000, 32 KB   |   RAM bootloader : 0x20000000, 32 KB
 * -------------------------------------------------------------------------- */

ENTRY(Reset_Handler)

MEMORY
{
    FLASH (rx)  : ORIGIN = 0x08000000, LENGTH = 32K
    RAM   (rwx) : ORIGIN = 0x20000000, LENGTH = 32K
}

_estack          = ORIGIN(RAM) + LENGTH(RAM);
_Min_Stack_Size  = 0x1000;

SECTIONS
{
    .isr_vector :
    {
        . = ALIGN(4);
        KEEP(*(.isr_vector))
        . = ALIGN(4);
    } > FLASH

    .text :
    {
        . = ALIGN(4);
        *(.text)
        *(.text*)
        . = ALIGN(4);
        _etext = .;
    } > FLASH

    .rodata :
    {
        . = ALIGN(4);
        *(.rodata)
        *(.rodata*)
        . = ALIGN(4);
    } > FLASH

    _sidata = LOADADDR(.data);

    .data :
    {
        . = ALIGN(4);
        _sdata = .;
        *(.data)
        *(.data*)
        . = ALIGN(4);
        _edata = .;
    } > RAM AT > FLASH

    .bss (NOLOAD) :
    {
        . = ALIGN(4);
        _sbss = .;
        *(.bss)
        *(.bss*)
        *(COMMON)
        . = ALIGN(4);
        _ebss = .;
    } > RAM

    /DISCARD/ :
    {
        *(.ARM.exidx*)
        *(.ARM.extab*)
        *(.eh_frame*)
    }
}

ASSERT((_ebss + _Min_Stack_Size) <= _estack,
       "Bootloader RAM overflow: .data + .bss + minimum stack exceed 32 KB")

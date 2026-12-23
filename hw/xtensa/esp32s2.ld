MEMORY
{
    iram (rx) : ORIGIN = 0x40022000, LENGTH = 128K
    dram (rw) : ORIGIN = 0x3FFE0000, LENGTH = 16K
}

ENTRY(_start)

SECTIONS
{
    .text : {
        . = ALIGN(4);
        KEEP(*(.text._start))
        *(.literal .literal.*)
        *(.text .text.*)
    } > iram

    .rodata : {
        . = ALIGN(4);
        *(.rodata .rodata.*)
    } > dram

    .bss (NOLOAD) : {
        . = ALIGN(16);
        *(.bss .bss.*)
        . = ALIGN(16);
        _stack_bottom = .;
        . += 4K;
        _stack_top = .;
    } > dram
}
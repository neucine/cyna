ENTRY(_start)

SECTIONS
{
  . = 0x40080000;

  .text : ALIGN(4096)
  {
    KEEP(*(.text._start))
    *(.text*)
    *(.rodata*)
  }

  .data : ALIGN(4096)
  {
    *(.data*)
  }

  .bss (NOLOAD) : ALIGN(4096)
  {
    __bss_start = .;
    *(.bss*)
    *(COMMON)
    . = ALIGN(8);
    __bss_end = .;
  }

  .stack (NOLOAD) : ALIGN(16)
  {
    . += 0x4000;
    __stack_top = .;
  }
}

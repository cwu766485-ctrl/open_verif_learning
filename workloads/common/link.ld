/* Private code/data/stack at 0x0100_0000; data both cores share lives in
 * .shared at 0x0200_0000. The replay maps private addresses to a per-core
 * window and keeps .shared at one physical address, so both L1s contend for
 * the same lines exactly as two threads of one program would. */
ENTRY(_start)
SECTIONS
{
  . = 0x01000000;
  .text   : { *(.text.start) *(.text*) }
  .rodata : { *(.rodata*) *(.srodata*) }
  .data   : { *(.data*) *(.sdata*) }
  .bss    : { *(.bss*) *(.sbss*) *(COMMON) }
  . = ALIGN(64);
  . = . + 0x4000;
  __stack_top = .;

  . = 0x02000000;
  .shared (NOLOAD) : { *(.shared*) }
}

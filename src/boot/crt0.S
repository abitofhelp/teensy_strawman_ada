/* ===========================================================================
 * crt0.S - Bare-metal startup for Teensy 4.1 (i.MX RT1062, Cortex-M7)
 * ---------------------------------------------------------------------------
 * The i.MX RT boot ROM jumps to ResetHandler (via IVT entry).  At that point
 * only flash (XIP) is usable, so this code runs from flash (.startup section)
 * until it has partitioned FlexRAM and copied .text into ITCM.
 *
 * Sequence ported verbatim from PJRC cores/teensy4 startup.c ResetHandler:
 *   1. Partition FlexRAM (GPR17/16/14) so DTCM (and the stack) become valid.
 *   2. Set the stack pointer.
 *   3. Enable the FPU.
 *   4. Copy .text -> ITCM, .data -> DTCM; zero .bss.
 *   5. Route pads to the fast GPIO6-9 block (so pin 13 = GPIO7 bit 3).
 *   6. Enter the Ada program (binder-generated `main` -> adainit -> main proc).
 * ===========================================================================
 */
    .syntax unified
    .thumb

    .section .startup, "ax", %progbits
    .global ResetHandler
    .type   ResetHandler, %function
    .thumb_func
ResetHandler:
    /* 1. FlexRAM bank partition - MUST precede any stack use (stack is in DTCM) */
    ldr  r0, =0x400AC044          @ IOMUXC_GPR_GPR17
    ldr  r1, =_flexram_bank_config @ value computed by the linker (symbol address)
    str  r1, [r0]
    ldr  r0, =0x400AC040          @ IOMUXC_GPR_GPR16
    ldr  r1, =0x00200007
    str  r1, [r0]
    ldr  r0, =0x400AC038          @ IOMUXC_GPR_GPR14
    ldr  r1, =0x00AA0000
    str  r1, [r0]

    /* 2. Stack pointer (DTCM now valid) */
    ldr  sp, =_estack
    dsb
    isb

    /* 3. Enable FPU: SCB->CPACR full access to CP10/CP11 */
    ldr  r0, =0xE000ED88          @ SCB_CPACR
    ldr  r1, [r0]
    ldr  r2, =0x00F00000
    orrs r1, r1, r2
    str  r1, [r0]
    dsb
    isb

    /* 4a. Copy .text -> ITCM : while (dst < end) *dst++ = *src++ */
    ldr  r0, =_stext
    ldr  r1, =_stextload
    ldr  r2, =_etext
1:  cmp  r0, r2
    bcs  2f
    ldr  r3, [r1], #4
    str  r3, [r0], #4
    b    1b
2:
    /* 4b. Copy .data -> DTCM */
    ldr  r0, =_sdata
    ldr  r1, =_sdataload
    ldr  r2, =_edata
3:  cmp  r0, r2
    bcs  4f
    ldr  r3, [r1], #4
    str  r3, [r0], #4
    b    3b
4:
    /* 4c. Zero .bss */
    ldr  r0, =_sbss
    ldr  r2, =_ebss
    movs r3, #0
5:  cmp  r0, r2
    bcs  6f
    str  r3, [r0], #4
    b    5b
6:
    /* 5. Route pads to fast GPIO6-9 (GPR26..29 = 0xFFFFFFFF).
          This is why pin 13 / pad GPIO_B0_03 is driven through GPIO7 bit 3. */
    ldr  r0, =0x400AC068          @ IOMUXC_GPR_GPR26
    mvn  r1, #0                   @ 0xFFFFFFFF
    str  r1, [r0]                 @ GPR26
    str  r1, [r0, #4]             @ GPR27
    str  r1, [r0, #8]             @ GPR28
    str  r1, [r0, #12]            @ GPR29
    dsb
    isb

    /* 6. Enter the Ada program.  `main` lives in ITCM (now populated); use an
          indirect call because flash->ITCM exceeds the bl branch range. */
    ldr  r0, =main
    blx  r0

    /* main must never return; trap if it does. */
7:  b    7b
    .size ResetHandler, . - ResetHandler

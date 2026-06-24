/* ===========================================================================
 * teensy41.ld - Linker script for bare-metal Ada on Teensy 4.1 (i.MX RT1062)
 * ---------------------------------------------------------------------------
 * Ported from PJRC cores/teensy4 (imxrt1062_t41.ld), the known-good layout for
 * this exact board.  Used with the GNAT light-cortex-m7df runtime (-nostartfiles).
 *
 * !!! BOOT-LAYOUT INVARIANT - DO NOT "FIX" THE FCB OFFSET TO 0x400 !!!
 * For i.MX RT1062 / RT1060 FlexSPI serial NOR XIP boot, the ROM expects the
 * 512-byte FlexSPI NOR configuration block (FCB) at flash OFFSET 0x000, and the
 * IVT at 0x1000.  Verified: RM Rev 3 sec 9.6.1.2 (FCB @ 0) + sec 9.7.1 / Table
 * 9-36 (IVT @ 0x1000 for FlexSPI/SEMC NOR).  The 0x400 figure that appears in
 * generic MCUXpresso examples is the IVT offset for SD/MMC/eMMC and SPI-NOR/
 * EEPROM boot devices - NOT the FlexSPI-NOR FCB - and 0x400 is also the FCB
 * offset for the *different* RT1170/RT1010 parts.  Do not change it here.
 * (Confirmed independently by GPT and Codex against RM Rev 3, 2026-06-23.)
 * ===========================================================================
 */

MEMORY
{
    ITCM  (rx) : ORIGIN = 0x00000000, LENGTH = 512K   /* code, copied from flash */
    DTCM  (rw) : ORIGIN = 0x20000000, LENGTH = 512K   /* .data/.bss/stack        */
    RAM   (rw) : ORIGIN = 0x20200000, LENGTH = 512K   /* OCRAM (unused here)     */
    FLASH (rx) : ORIGIN = 0x60000000, LENGTH = 7936K  /* FlexSPI NOR (8MB - hdrs)*/
    ERAM  (rw) : ORIGIN = 0x70000000, LENGTH = 16384K /* PSRAM (T4.1, unused)    */
}

ENTRY(ImageVectorTable)

SECTIONS
{
    /* --- Boot headers consumed by the i.MX RT boot ROM --------------------- */
    .text.headers : {
        KEEP(*(.flashconfig))            /* FCB at flash origin 0x60000000     */
        FILL(0xFF)
        . = ORIGIN(FLASH) + 0x1000;      /* IVT at 0x60001000                  */
        KEEP(*(.ivt))
        KEEP(*(.bootdata))               /* boot data at 0x60001020            */
        . = ALIGN(1024);
    } > FLASH

    /* --- Startup runs XIP from flash (ITCM/DTCM not yet populated) --------- */
    .text.code : {
        KEEP(*(.startup))                /* crt0 ResetHandler                  */
        . = ALIGN(4);
        KEEP(*(.init))
        __preinit_array_start = .;
        KEEP(*(.preinit_array))
        __preinit_array_end = .;
        __init_array_start = .;
        KEEP(*(.init_array))
        __init_array_end = .;
        . = ALIGN(4);
    } > FLASH

    /* --- Application code: runs from ITCM, loaded from flash --------------- */
    .text.itcm : {
        . = . + 32;                      /* keep addr 0 clear (NULL-deref trap)*/
        *(.text*)
        . = ALIGN(16);
    } > ITCM  AT> FLASH

    .ARM.exidx : {
        __exidx_start = .;
        *(.ARM.exidx* .ARM.extab* .gnu.linkonce.armexidx.*)
        __exidx_end = .;
    } > ITCM  AT> FLASH

    /* --- Initialised data + read-only data: run from DTCM, loaded from flash */
    .data : {
        *(.rodata*)
        *(.data*)
    } > DTCM  AT> FLASH

    /* --- Zero-initialised data: DTCM ------------------------------------- */
    .bss (NOLOAD) : {
        . = ALIGN(4);
        *(.bss*)
        *(COMMON)
        . = ALIGN(32);
    } > DTCM

    /* --- Command Sequence File placeholder; ends the flash image ---------- */
    .text.csf : {
        FILL(0xFF)
        . = ALIGN(1024);
        KEEP(*(.csf))
        __text_csf_end = .;
    } > FLASH

    /* --- Symbols consumed by crt0 (startup) ------------------------------- */
    _stext      = ADDR(.text.itcm);
    _etext      = ADDR(.text.itcm) + SIZEOF(.text.itcm) + SIZEOF(.ARM.exidx);
    _stextload  = LOADADDR(.text.itcm);

    _sdata      = ADDR(.data);
    _edata      = ADDR(.data) + SIZEOF(.data);
    _sdataload  = LOADADDR(.data);

    _sbss       = ADDR(.bss);
    _ebss       = ADDR(.bss) + SIZEOF(.bss);

    /* FlexRAM partition: 16 banks x 32K.  ITCM banks = ceil(itcm code / 32K);
       remaining banks are DTCM.  GPR17 is loaded with this 2-bits-per-bank word
       (01=ITCM, 10=DTCM).  Stack tops the DTCM region. */
    _itcm_block_count    = (SIZEOF(.text.itcm) + SIZEOF(.ARM.exidx) + 0x7FFF) >> 15;
    _flexram_bank_config = 0xAAAAAAAA | ((1 << (_itcm_block_count * 2)) - 1);
    _estack              = ORIGIN(DTCM) + ((16 - _itcm_block_count) << 15);

    _flashimagelen = __text_csf_end - ORIGIN(FLASH);
}

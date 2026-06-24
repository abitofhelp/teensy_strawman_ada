# Review ask — will this Teensy 4.1 bare-metal startup survive the move to tasking?

**For:** GPT and Codex (independent reads welcome).
**Status:** The ZFP blink **works on real hardware** (Teensy 4.1 / i.MX RT1062). The boot
image verified byte-perfect (FCB@0x60000000, IVT@0x60001000 = 0x432000D1 / entry 0x60001401 /
DCD 0; `_estack`=0x20078000; `_flexram_bank_config`=0xAAAAAAAB) and the LED blinks. So crt0's
core logic is proven.

**Why we're still asking:** (1) this is a **reusable template** (it seeds a hybrid starter app
and a future custom board); (2) the blink takes **no interrupts and uses no FP**, so it does not
exercise the parts the **next** step needs. Next step = swap the `light-cortex-m7df` (ZFP) runtime
for **`light-tasking-cortex-m7df`** and run the blink as a **Jorvik periodic task** using
`Ada.Real_Time` (SysTick-driven). We want to catch startup gaps *before* building tasking on top.

Runtime: GNAT FSF `gnat_arm_elf` 15.1.2, `light-cortex-m7df`, `-nostartfiles -nolibc`. We author
the whole startup. The runtime injects `-mcpu=cortex-m7 -mfpu=fpv5-d16 -mfloat-abi=hard -mthumb`.

## crt0.S (the startup we wrote; runs XIP from flash, then enters `main` in ITCM)

```asm
ResetHandler:                    @ .startup section, runs from flash (XIP)
    ldr r0,=0x400AC044 ; ldr r1,=_flexram_bank_config ; str r1,[r0]  @ GPR17 FlexRAM partition
    ldr r0,=0x400AC040 ; ldr r1,=0x00200007           ; str r1,[r0]  @ GPR16
    ldr r0,=0x400AC038 ; ldr r1,=0x00AA0000            ; str r1,[r0]  @ GPR14
    ldr sp,=_estack ; dsb ; isb                                       @ stack (DTCM)
    ldr r0,=0xE000ED88 ; ldr r1,[r0] ; ldr r2,=0x00F00000 ; orrs r1,r1,r2 ; str r1,[r0] ; dsb ; isb  @ FPU CPACR
    @ copy .text->ITCM (_stext<-_stextload.._etext); copy .data->DTCM; zero .bss   (word loops)
    ldr r0,=0x400AC068 ; mvn r1,#0 ; str r1,[r0] ; str r1,[r0,#4] ; str r1,[r0,#8] ; str r1,[r0,#12]  @ GPR26..29 fast GPIO
    dsb ; isb
    ldr r0,=main ; blx r0          @ indirect: flash->ITCM exceeds bl range
1:  b 1b
```

Linker (`teensy41.ld`): `.text.itcm` VMA=ITCM(0x0) LMA=flash; `.data`/`.bss`→DTCM(0x20000000);
1024-byte-aligned vector table is NOT currently emitted; we do **not** set `SCB_VTOR`, do **not**
configure cache/MPU, do **not** start the PLL (core runs at boot-ROM default clock).

## Deviations from PJRC's proven ResetHandler (both worked on HW — confirm they're safe)

- **D1:** we enable the FPU *before* the .data/.bss copies; PJRC does it after.
- **D2:** we set GPR26..29 (fast GPIO) after the copies (PJRC: same, post-copy) — fine?

## Questions (priority on the tasking transition)

1. **Vector table / `SCB_VTOR`.** We emit no Cortex-M vector table and leave VTOR at reset. For
   `light-tasking` with SysTick + `Ada.Real_Time`: does the GNAT light-tasking runtime **supply**
   its own vector table (and set VTOR), or must crt0 provide one (1024-byte aligned) and set VTOR?
   Where should it live (flash XIP vs RAM)?
2. **Cache after ITCM copy.** M7 L1 caches are off at reset (why our copy works). When we enable
   caches for the tasking build, do we need an **I-cache invalidate / DSB-ISB** after copying code
   into ITCM, and an MPU setup like PJRC's `configure_cache()`? Or is ITCM exempt (TCM not cached)?
3. **`Ada.Real_Time` time base.** Does `light-tasking-cortex-m7df` drive its clock from **SysTick**?
   If so it needs a known core frequency — but we never start the PLL (running at the ROM default).
   To get correct real-time semantics, must we (a) set a defined core clock (PLL/`set_arm_clock`
   equivalent) and (b) tell the runtime the frequency? Where is that configured for an Alire/GNAT
   light-tasking runtime (a BSP `Device_Configuration`? a `s-bbpara`/board clock constant?)?
4. **FPU + interrupts.** With tasks + interrupts and a DP FPU, anything needed for lazy stacking
   (`FPCCR` ASPEN/LSPEN) or is the default fine for Jorvik?
5. **Stacks.** Our FlexRAM split is 1 ITCM bank + 15 DTCM banks (≈480 KB DTCM), stack tops DTCM.
   Any conflict with how the light-tasking runtime lays out the environment task stack, per-task
   stacks, and secondary stack? Anything we must reserve/align?
6. **Transition checklist.** Beyond `for Runtime ("Ada") use "light-tasking-cortex-m7df"`, what
   else changes — interrupt vector wiring, a SysTick handler the runtime expects by name, GNARL
   init, `pragma Profile (Jorvik)`, restrictions? A concise "ZFP → light-tasking" diff would help.

## Lower-priority correctness spot-checks

7. `ldr r1,=_flexram_bank_config` then `str r1,[GPR17]` uses the linker symbol's **address**
   (=0xAAAAAAAB) as the value, matching PJRC's `&_flexram_bank_config`. Correct idiom?
8. The link emits a "LOAD segment with RWX permissions" warning (ITCM is RWX-ish). Acceptable for
   bare metal, or worth splitting segments?

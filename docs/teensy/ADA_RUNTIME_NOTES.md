# Teensy 4.1 — Ada/GNAT Runtime Notes

GNAT/Alire-specific construction of the bare-metal Ada runtime. Hardware facts (boot block, memory
map, LED) live in `HARDWARE_NOTES.md` (language-neutral). Toolchain: **GNAT FSF/Community** (not Pro)
via Alire, `gnat_arm_elf` aligned to the native default (currently **15.1.2**; 15.2.1 available).

Build discipline: `alr` drives builds; raw tools via `alr exec -- <tool>`.

---

## Runtime tiers (decision)

| Tier | Runtime | Tasking | When |
|---|---|---|---|
| **ZFP / light** | `light-cortex-m7df` | none | **Strawman blink (now)** |
| **light-tasking** | `light-tasking-cortex-m7df` | **Jorvik** (Ada 2022) / Ravenscar | `hybrid_teensy_app_ada` real app |
| embedded | `embedded-cortex-m7df` | full Ada tasking | only if we outgrow Jorvik |

**Decision:** strawman = ZFP. Real app = **Jorvik** profile on a custom `light-tasking` runtime
(SPARK-analyzable; deterministic per @embedded; full tasking would foreclose SPARK). `bb-runtimes`
generates ZFP and light-tasking from the **same board config**, so BSP/linker/startup is ~90% shared;
light-tasking later adds GNARL + a hardware clock (SysTick or GPT/PIT for `Ada.Real_Time`).

---

## Closest donor

**No i.MX RT / Teensy target exists in `bb-runtimes`.** Base on the **generic `light-cortex-m7df`**
(double-precision M7). An STM32F7 BSP is a *structural* template only — we supply the i.MX RT memory
map + FlexSPI boot block ourselves (out of `startup-gen` scope).

## What we must author

- `link.ld` / `memory-map.ld` — i.MX RT regions + the FlexSPI **FCB/IVT/bootdata** boot sections (hand-authored; `startup-gen` does not emit these).
- `crt0.S` / startup — vector table, reset handler, FlexRAM GPR17/16/14, `.data`/`.bss` init, jump to main. (`startup-gen -P <prj> -l link.ld -s crt0.S` can scaffold from a `Device_Configuration` package.)
- `<board>_bsp.gpr` with a `Device_Configuration` (CPU, memory banks, IRQ count, boot memory).
- `s-textio.adb` (`System.Text_IO`) backend — Teensy USB-CDC or LPUART (deferred; not needed to blink).
- `Last_Chance_Handler` (`__gnat_last_chance_handler`, Export/C) — trap on failed check; spin / error blink.

## Boot-header section model (GPT-reviewed 2026-06-23)

Mirror PJRC's shape — FCB at FLASH origin `0x6000_0000`, IVT at `+0x1000`:

```ld
MEMORY { FLASH (rx) : ORIGIN = 0x60000000, LENGTH = ... }
SECTIONS {
  .boot_headers : {
    KEEP(*(.flashconfig))      /* 0x6000_0000, 512-byte FCB/FDCB */
    FILL(0xFF)
    . = ORIGIN(FLASH) + 0x1000;
    KEEP(*(.ivt))              /* 0x6000_1000 */
    KEEP(*(.bootdata))         /* 0x6000_1020 (IVT is 32 bytes) */
    KEEP(*(.dcd_data))         /* optional — Teensy omits */
  } > FLASH
}
```
FCB offset `0x000` confirmed for RT1062 (NOT 0x400 — that's RT1170/1010). See `HARDWARE_NOTES.md` §1.

## Target switches

Codegen (GPR **Compiler** package, must match the runtime's own build):
`-mcpu=cortex-m7 -mfpu=fpv5-d16 -mfloat-abi=hard -mthumb -ffunction-sections -fdata-sections`

Link (GPR **Linker** package): `-T src/link.ld -Wl,--gc-sections -nostartfiles`

Runtime + target: `for Target use "arm-eabi";` and `for Runtime ("Ada") use "light-cortex-m7df";`
(named) — or a path / `--RTS=<dir>` for a fully custom RTS.

Keep arch flags in the **`.gpr`**, not raw in `alire.toml` (so `alr build`, direct `gprbuild`, and the
RTS build all agree). `alire.toml` `[gpr-set-externals]` only for scenario variables (e.g. `LOADER`).

## Restrictions for the blink

`No_Tasking`, `No_Exception_Propagation` (+ optionally `No_Exception_Handlers`), `No_Allocators`,
`No_Secondary_Stack` (if unused), `Discard_Names`. ZFP has no exception propagation → failed checks /
`raise` go straight to `Last_Chance_Handler`.

## Toolchain facts (resolved 2026-06-23)

- [x] FSF `gnat_arm_elf` 15.1.2 **ships `light-cortex-m7df`** (generic CPU-only ZFP, double-precision)
      at `<toolchain>/arm-eabi/lib/gnat/`. `ld_user`/`gnat_user` are empty → we author linker +
      startup + Last_Chance_Handler. `startup_gen` is **NOT** bundled (hand-author crt0/linker).
- [x] Runtime name confirmed: `light-cortex-m7df`. Tasking tier dir would be `light-tasking-*`,
      but **only board-specific ones ship** (stm32f746disco, nrf52840, …) — NO generic M7 tasking RTS.

## Phase 2 — ZFP → light-tasking / Jorvik transition (GPT + Codex reviewed 2026-06-23)

Verdict: the ZFP crt0 boot core is **validated solid** (FPU-before-copy safe; FlexRAM idiom correct;
TCM not cached so DSB/ISB-before-branch suffices; RWX warning acceptable). BUT the tasking move is a
**custom RTS/BSP project**, not a `for Runtime use "light-tasking-cortex-m7df"` swap — that runtime
does not exist. **The runtime (not crt0) owns the SysTick/PendSV/VTOR/stack contracts.** Donor RTS:
`light-tasking-stm32f746disco` (also Cortex-M7 / fpv5-d16).

Required pieces for the Teensy light-tasking RTS/BSP:
1. **Vector table (mandatory).** GNAT ARMv7-M tasking expects `__vectors` / `System_Vectors`,
   1024-byte aligned, with SysTick/PendSV/SVC/IRQ routed to the GNAT traps
   `__gnat_sys_tick_trap`, `__gnat_pend_sv_trap`, `__gnat_sv_call_trap`, `__gnat_irq_trap`.
   `System.BB.CPU_Primitives.Initialize_CPU` sets `VTOR := System_Vectors'Address`. Flash is fine
   (RAM only for dynamic patching). Provide via an RT1062 `handler.S`.
2. **Deterministic clock contract.** The runtime drives SysTick at 1 kHz:
   `Tick_Period := Clock_Frequency / 1000`, where `Clock_Frequency` comes from board params
   (`s-bbpara.ads` / `Board_Parameters.Main_Clock_Frequency`). So: **set a known PLL/core clock**
   before the runtime initializes SysTick and **encode that exact frequency** in the board params
   (the ZFP blink's "run at ROM default, don't care" no longer holds — `Ada.Real_Time` needs truth).
3. **Tasking linker symbols.** GNAT imports `__stack_start`, `__stack_end`, uses
   `.noinit.interrupt_stacks`, and allocates per-task stacks as data/BSS. Add these to the linker
   script and **ASSERT** that `.text.itcm` + DTCM content + all runtime/task stacks fit the *actual*
   FlexRAM split (don't let the script assume the full 512K ITCM **and** 512K DTCM exist — FlexRAM
   gives banks to one or the other).
4. **FPU + interrupts.** Keep CPACR enable; set `Has_FPU := True`; explicitly set FPCCR
   `ASPEN|LSPEN` for deterministic lazy FP stacking (GNAT context switch saves/restores s16–s31).

ZFP→light-tasking diff checklist: custom board RTS dir + `s-bbpara.ads` + board/MCU params;
RT1062 `handler.S` vector table; BSP SysTick/NVIC/clock setup; tasking linker symbols;
`pragma Profile (Jorvik)`; remove `No_Tasking`; keep `Last_Chance_Handler`. Cache/MPU setup
(PJRC `configure_cache` as donor) only needed before enabling D-cache for FlexSPI/OCRAM/peripherals.

### Phase 2 approach DECISION (two parallel best-practice surveys, 2026-06-23)

**Confirmed best-practice (not a workaround): generate a custom light-tasking + embedded RTS for
i.MX RT1062 via AdaCore `bb-runtimes`, working from the `damaki/community-bb-runtimes` fork**, and
publish as Alire crates (`light_tasking_imxrt1062` / `embedded_imxrt1062`). Rationale:
- Same generator that produced our `light-cortex-m7df` — canonical, tracks the toolchain.
- The community fork is actively maintained (v15.4.0, May 2026) and has a **live precedent**: it
  shipped **RP2350** light-tasking+embedded crates with **Ravenscar AND Jorvik** — a board AdaCore
  doesn't ship, exactly our situation. Copy its recipe + Alire packaging.
- GNAT light-tasking **enforces Jorvik by default** → Ada 2022 satisfied; GNARL base is SPARK-provable.
- `embedded` (full tasking) is generated **free** from the same board definition.

**De-risk:** no prior Ada i.MX RT port exists (first-of-kind), BUT the hardest, STM32-absent part —
the **FlexSPI FCB/IVT boot image + ITCM/DTCM/FlexRAM memory map** — is exactly what our ZFP strawman
already builds and **hardware-proves**. We port our proven `crt0.S`/`teensy41.ld`/FCB into the board
definition; donor for the rest = bb-runtimes `stm32f7x9` (closest Cortex-M7DF).

**Board files to author (donor `stm32f7x9`):** `build_rts.py` board class; `memory-map.ld` (our
ITCM/DTCM/OCRAM/FlexSPI + boot headers); `setup_pll.adb` (i.MX **CCM/ANADIG PLL — set a KNOWN core
clock**, e.g. 600 MHz — the ZFP "ROM default, don't care" no longer holds); `s-bbpara.ads`
`Clock_Frequency` = that clock (SysTick driver `gnarl/s-bbbosu.adb` uses `Tick = Clock_Frequency/1000`
@ 1 kHz); `a-intnam.ads` + `s-bbmcpa.ads` + `handler.S` (i.MX NVIC ~160 IRQs, regen via svd2ada);
`start-common.S` (M7 cache/FPU + FlexRAM partition — from our crt0). Build via `ravenscar_build.gpr`.

**Alternatives culled:** adapt `stm32f746disco` in-place = rots / not regenerable (use only as a file
donor *inside* the fork); `cortex-gnat-rts` = FreeRTOS substrate, no M7/i.MX RT, GPL-3 no-exception →
dead-end; **a0b** (godunko) = modern, Apache-2.0, `a0b_armv7m` covers M7, rides `light-cortex-m7df`
(no GNARL port), STM32H723 M7 donor — but **NOT Ravenscar/Jorvik** (custom async) + bus-factor-1 →
**held as FALLBACK** if strict Jorvik is ever relaxed; full `embedded` = comes free; Ada_Drivers_Library
= HAL/drivers for the Infrastructure layer, not the runtime.

**Effort:** realistically multi-day to ~1–3 weeks incl. bring-up — NOT a same-week item. Thursday demo
= the ZFP blink (Ada) + Rust strawman; this Phase 2 proves the tasking architecture is **doable and
quality**, which the survey confirms.

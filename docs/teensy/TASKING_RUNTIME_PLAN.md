# Teensy 4.1 light-tasking / Jorvik runtime — implementation blueprint

How we add an `imxrt1062` target to `damaki/community-bb-runtimes` to generate GNAT
`light`, `light-tasking` (Jorvik), and `embedded` runtimes for the Teensy 4.1
(i.MX RT1062, Cortex-M7, ARMv7E-M, double-precision FPU), published as Alire crates.

Derived from a full read of the community-bb-runtimes sources (2026-06-24). The
hardware-neutral facts are in `HARDWARE_NOTES.md`; the ZFP-side runtime notes and the
Phase 2 startup review are in `ADA_RUNTIME_NOTES.md`.

## Three-source strategy (design decision)

RP2350 is **Cortex-M33 / ARMv8-M, dual-core, TIMER-based** — wrong for runtime logic.
So we split sources:

| Layer | Source |
|---|---|
| Packaging (templates/, ld/ layout, Alire crate gen) | `rp2350_src/` |
| Runtime logic (single-core ARMv7-M, **SysTick**, M7 cache/FPU/TCM) | `stm32g4_src` + `bb-runtimes/arm/stm32` + the **shared** `bb-runtimes/src/s-bbbosu__armv7m.adb` (not authored) |
| Boot image + memory map (FCB/IVT/bootdata, FlexRAM, ITCM/DTCM/OCRAM/FlexSPI) | our proven `teensy_strawman` `teensy_boot.c` / `crt0.S` / `teensy41.ld` |

Key: GNARL's SysTick + NVIC body already exists upstream (`s-bbbosu__armv7m.adb`,
`Tick_Period := Clock_Frequency/1000`). We supply **parameters + the vector table +
the i.MX boot/clock/memory pieces**, not new tasking logic.

## Registration (what to add to the repo)

- `build-rts.py`: an `Imxrt1062` class modeled on the single-core `Stm32G4`
  (`ArmV7MArch_Patched` parent → picks up the patched `s-bbbosu` race fix), overriding
  the CPU to `-mcpu=cortex-m7 -mfpu=fpv5-d16 -mfloat-abi=hard`, `loaders=("ROM",)`,
  `has_double_precision_fpu=True`, `system_ads = {light: system-xi-arm.ads,
  light-tasking: system-xi-cortexm4-sfp.ads, embedded: system-xi-cortexm4-full.ads}`;
  register it in the `build_configs(target)` dispatch.
  ⚠ verify whether `CortexM4F` hard-codes cortex-m4/fpv4 (may need to subclass
  `ArmV7MTarget` and replicate the `Stm32` cortex/fpu override).
- `generate-runtimes.sh` + `create-release-manifests.sh`: add `"imxrt1062"` to the
  `all_targets` arrays.
- `patch-runtime.py`: add `"imxrt1062": "imxrt1062_src"` to `target_src_dirs`.

Flow: `build-rts.py imxrt1062` emits `install/<profile>-imxrt1062/` → `patch-runtime.py`
renders `imxrt1062_src/templates/*.in` + copies `ld/` → `create-release-manifests.sh`
runs `alr publish` per profile.

## `imxrt1062_src/` file-by-file checklist

| File | Base on | i.MX RT1062 specifics |
|---|---|---|
| `s-bbpara.ads` | `stm32g4_src/s-bbpara.ads` | `Clock_Frequency := Board_Parameters.Main_Clock_Frequency`; `NVIC_Priority_Bits := 4`; `Has_FPU/Has_VTOR := True`; `Is_ARMv6m := False`; `Max_Number_Of_CPUs := 1` |
| `s-bbbopa.ads` | `stm32g4_src/s-bbbopa.ads` | `Main_Clock_Frequency` = the **actual SysTick source clock** after `setup_pll` (e.g. 600 MHz) |
| `s-bbmcpa.ads` | `bb-runtimes/arm/stm32/stm32f7x9/s-bbmcpa.ads` | `Number_Of_Interrupts := 160` (confirm from RM); drop STM32 `PWR_*` |
| `s-bbbosu.adb` | **REUSE upstream `s-bbbosu__armv7m.adb`** (via `ArmV7MArch_Patched`) | none — relies on `Clock_Frequency` |
| `s-bbsumu`/`s-bcpcst` | **REUSE upstream generic/armv7m** | none — single core; do NOT copy rp2350 dual-core |
| `svd/a-intnam.ads` | `stm32g4_src/svd/a-intnam-G4xx.ads` (single-core) | ~160 i.MX RT IRQ names (svd2ada) |
| `svd/handler.S` | `stm32g4_src/svd/handler.S` | `__vectors` ~160 IRQs; **`.p2align 10` (1024B — M7)** not `.p2align 9`; SVC/PendSV/SysTick/IRQ → `__gnat_*_trap` |
| `start-common.S` | `bb-runtimes/arm/stm32/start-common.S` | keep M7 CPACR(`0xF<<20`)+I/D-cache; **replace TCM tail with FlexRAM idiom from our crt0.S**: GPR17=&_flexram_bank_config, GPR16=0x00200007, GPR14=0x00AA0000 (`0x400AC044/40/38`) **before stack use** |
| `start-rom.S` | `bb-runtimes/arm/stm32/start-rom.S` | `.vectors0`, `.data`/`.bss` copy, `bl _ada_setup_pll`, `#include` boot header |
| `boot_image.S.inc` | role from `rp2350_src/image_def.S.inc`; **content from our `teensy_boot.c`** | `.flashconfig` FCB (tag 0x42464346, sflashA1Size 0x00800000), `.ivt` (0x432000D1, DCD=0), `.bootdata`; FCB@0x000, IVT@0x1000 (NOT 0x400) |
| `ld/common-ROM.ld` | `stm32g4_src/ld/common-ROM.ld` + boot SECTIONS from `teensy41.ld` | `.text.headers`, `.text.itcm > ITCM AT> FLASH`, `.data > DTCM`; FlexRAM symbols (`_flexram_bank_config`,`_estack`,`_flashimagelen`); **tasking symbols `__stack_start/__stack_end`, `.noinit.interrupt_stacks`**; region aliases `sram_*`,`ccm_da` |
| `ld/flash-8/memory-map.ld` | `rp2350_src/ld/flash-2/memory-map.ld` + `teensy41.ld` | ITCM 0x0/512K, DTCM 0x20000000/512K, OCRAM 0x20200000/512K, FLASH 0x60000000/7936K, ERAM 0x70000000 |
| `setup_pll.ads/.adb` | `rp2350_src/setup_clocks.ads` + `stm32g4_src/setup_pll.adb` | i.MX **CCM + CCM_ANALOG (ANADIG) ARM PLL** to a known core clock; export `_ada_setup_pll` |
| `svd/i-imxrt1062*.ads` | `rp2350_src/svd/i-rp2350*.ads` (svd2ada) | only CCM, CCM_ANALOG, IOMUXC_GPR |
| `templates/*` | `rp2350_src/templates/*` | drop `Max_CPUs`/picobin/multicore knobs; rename config → `Imxrt1062_Runtime_Config`; `ravenscar_build.gpr.in` single `a-intnam.ads`; add clock/`Flash_Size` knobs; `gnat_arm_elf = "^15"` |
| `README.md` | `rp2350_src/README.md` | i.MX usage; no multicore |

## Riskiest items (pre-build review gate — see exports/tasking_runtime_review.md)

1. **SysTick clock source MUST equal `Clock_Frequency`** (`Tick = Clock_Frequency/1000`). Mismatch silently breaks `Ada.Real_Time`. Pin a known core clock, verify SysTick source on HW. *(highest risk)*
2. **FlexRAM partition before stack use** — fold GPR17/16/14 into `start-common.S` before the `.vectors0` SP is dereferenced. Ordering-bug risk.
3. **Vector alignment** — M7 needs 1024B VTOR; bump `handler.S` to `.p2align 10`.
4. **`CortexM4F` base** may hard-code cortex-m4/fpv4 — confirm override path to m7/fpv5-d16.
5. **`system-xi-cortexm4-*`** suitability for M7 DP-FP context (s16–s31 save/restore).
6. **Stack/heap placement** in DTCM vs OCRAM + FlexRAM split ASSERTs (don't assume full 512K ITCM *and* 512K DTCM).
7. **FCB offset invariant** 0x000/IVT 0x1000 must survive into the generated linker script.
8. **`embedded` profile pulls C** — ensure i.MX switches survive in `runtime_build.gpr.in`.

## Open questions
- Exact `Number_Of_Interrupts` from the RM NVIC table (~160 placeholder).
- Time source: **SysTick** (recommended, matches donor) vs GPT/PIT.
- GNARL stack/heap region (DTCM vs OCRAM); ROM-applied FlexRAM default split.
- Expose core clock as an Alire config knob or hard-pin it.

## Codex review (2026-06-24) — findings + the build ladder

Approach validated; one real hazard. Resolutions:
- **HIGH — boot order (risk #2 confirmed).** The donor `start-rom.S` vector table word[0] =
  `__stack_end` (DTCM), so a *standard* Cortex-M reset would load MSP into DTCM before
  `_start_rom` runs — invalid until FlexRAM is partitioned. Fix: author a custom `start-rom.S`
  whose `_start_rom` does `GPR17/GPR16/GPR14` **first** (using the valid stack the boot ROM
  hands us — no DTCM access yet), then switches MSP to `__stack_end`, then `.data`/`.bss` +
  `_ada_setup_pll` + `main`. This mirrors our proven `crt0.S`. Do NOT rely on the
  vector-table MSP-load mechanism on i.MX RT (ROM hands off by jumping to the IVT entry).
- **MEDIUM — clock.** ROM-default core clock is **396 MHz**, not 600. `setup_pll.adb` must
  reach 600 MHz **before** the GNARL tick init, and should derive from / assert against
  `s-bbbopa.Main_Clock_Frequency`. SysTick on processor-clock source is fine at 600 MHz.
- **MEDIUM — Thumb bit (FIXED).** `boot_image.S.inc` IVT entry now `.word _start_rom + 1`.
- **build-rts.py — use `CortexM7DF`** (the M7 double-FP class) with overrides, OR a direct
  `ArmV7MTarget` subclass with `-mcpu=cortex-m7 -mfpu=fpv5-d16`; explicitly override
  `system_ads` (the inherited M7 mapping looked light-only). **Do NOT subclass `CortexM4F`.**
- **Confirmed/closed:** `Number_Of_Interrupts = 160` (RM Table 4-2; TODO removed),
  `.p2align 10` for `__vectors` (16+160 entries = 704 B → 1024-B align), `NVIC_Priority_Bits
  = 4`, `CSF = 0` fine for open/unsigned boot (no placeholder needed), FCB 0x000 / IVT 0x1000
  / bootdata 0x1020 correct.
- **system-xi-cortexm4-sfp.ads** likely OK for M7 (FP behaviour comes from switches + PendSV
  context code) — but **test `Long_Long_Float` across a task switch early**.
- **Doc-drift strategy** endorsed: derive + mechanical-enforce + pointer-docs (no copied values).
- **Flash length comment (FIXED):** `7936K` = 8 MB − 256K reservation (PJRC-style), now stated.

**The build ladder (Codex-endorsed incremental path):**
1. Author a minimal `start-rom.S` that solves FlexRAM-before-DTCM-stack (the HIGH item).
2. Register the board (`build-rts.py` `CortexM7DF`-based class) and build the **`light`** profile.
3. Hardware-test a `light` (ZFP) blink built *with this runtime* (validates boot/clock path).
4. Enable tasking/SysTick (`light-tasking`/Jorvik); test a periodic task + `Long_Long_Float`.

## GPT review (2026-06-24) — corroboration + sharper gates

GPT independently **corroborated** Codex: FlexRAM-before-SP is the one true stop-and-fix;
XIP/all-DTCM first port is sound; STM32G4/ARMv7-M is the right logic donor; make the M7/DP-FPU
target identity explicit (not `CortexM4F`); derive-don't-copy docs are right; build-first.
Deltas/refinements:
- **Thumb-bit conflict RESOLVED toward GPT:** reverted to `.word _start_rom` (linker resolves
  odd via the `|T` rule for a `.thumb_func`); **verify post-link** (`objdump -s -j .ivt` → odd
  entry, like the proven `0x60001401`). Do NOT blindly use `+1`.
- **Explicit `_start_rom` shape given:** GPR17/16/14 with NO stack/push/BL before, then `dsb;isb`,
  then `ldr sp,=_estack` (=0x2008_0000 for all-DTCM), then `b _start_common`. Fork the donor
  `start-rom.S` for imxrt1062 if it can't do this cleanly.
- **SysTick clock rule (critical):** if the GNARL ARMv7-M body sets `SYST_CSR.CLKSOURCE=1`
  (processor clock) use `600_000_000` → LOAD=599_999; if it uses the EXTERNAL ref use `100_000`.
  Never mix. → VERIFY `CSR_Clk_Source` in `s-bbbosu__armv7m.adb` before trusting 600 MHz.
- **M7 DP-FPU context switch = unproven (P0-7):** audit the PendSV/context-switch FP save path
  (s16–s31 / lazy stacking) before allowing any FP-using task; integer blink won't reveal a gap.
- **Mechanical ASSERTs added** to `common-ROM.ld` (IVT@0x1000, bootdata@0x1020, FlexRAM=0xAAAAAAAA,
  DTCM origin/length, DTCM overflow, flash overflow; `__vectors` 1024-align ASSERT to follow with
  handler.S). `_Static_assert(__NVIC_PRIO_BITS==4)` against CMSIS recommended.
- **Release "sanity report":** after each build dump FCB/IVT/IVT-entry/bootdata start+len/CSF/
  __vectors addr+align/_flexram_bank_config/_estack/Clock_Frequency/SysTick-source as evidence.
- **CSF:** GPT suggests keeping the PJRC placeholder for the *first* boot (minimize delta), then
  CSF=0 as a separate change. We currently use CSF=0 (both agree it's safe on open boot) — revisit
  if first boot misbehaves.

### P0 acceptance gates (must pass before/at first tasking hardware boot)
- P0-1: `_start_rom` does FlexRAM GPR17/16/14 before MSP load or any BL/push.
- P0-2: IVT entry odd after link; FCB=0x60000000, IVT=0x60001000, BootData=0x60001020.
- P0-3: `__vectors` = 176 entries, 1024-byte aligned.
- P0-4: `SCB_VTOR` set to `__vectors` before SysTick is enabled.
- P0-5: SysTick CLKSOURCE choice matches `Clock_Frequency` exactly.
- P0-6: build-rts target identity explicitly Cortex-M7 / fpv5-d16 / hard-float.
- P0-7: PendSV/context-switch FP save path audited before any FP-using task.
- P0-8: first tasking boot keeps caches off, XIP/all-DTCM.

## Working location
Upstream studied at `~/Ada/github.com/damaki/community-bb-runtimes` (bb-runtimes
submodule initialized). For the contribution we fork that repo; the `imxrt1062_src/`
work and a build will live there, not in this strawman.

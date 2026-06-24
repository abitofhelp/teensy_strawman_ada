# Teensy 4.1 / i.MX RT1062 — Hardware Notes (language-neutral)

**Scope:** Facts needed to boot bare-metal code on the Teensy 4.1 (NXP i.MX RT1062, ARM Cortex-M7)
and blink the onboard LED. **Language-neutral** — reused by both the Ada and the future Rust effort,
and by the future custom board that reuses these components.

**Confidence tags:** `[C]` confirmed from working source (PJRC `cores/teensy4` and/or `teensy4-rs`);
`[V]` value still to be verified against the NXP i.MX RT1060 Reference Manual (RM, rev 3, "System Boot"
and IOMUXC/GPIO chapters) before we trust the literal hex.

Primary sources: PJRC `PaulStoffregen/cores/teensy4` (canonical, runs on this exact board),
`mciantyre/teensy4-rs` + `imxrt-rs` (boot block as structured data). Reference PDFs in `./reference/`.

---

## 1. Boot model (FlexSPI NOR XIP from external QSPI flash)

The i.MX RT1062 boot ROM reads a fixed-layout image from FlexSPI flash base **`0x6000_0000`**.
Teensy's separate bootloader chip (HalfKay) handles USB programming; the boot ROM still parses
the image headers below.

| Structure | Flash offset | Abs address | Size | Notes |
|---|---|---|---|---|
| **FCB** (FlexSPI Config Block) | **`0x000`** `[C, PJRC]` ✅ | `0x6000_0000` | 512 B | PJRC `.flashconfig` at FLASH origin. **RESOLVED 2026-06-23 (GPT-verified):** offset `0x000` is correct for RT1062. The `0x400` figure belongs to **RT1170/RT1010** (different security-peripheral generation) and to the older RM **Rev 2**; RM **Rev 3** corrects it to offset 0. NXP rule: RT1050/1060/1020/1015 → `0x000`; RT1170/1010 → `0x400`. Do NOT move the FCB to 0x400 for this board. |
| **IVT** (Image Vector Table) | `0x1000` | `0x6000_1000` | 32 B | 8 × u32 |
| **Boot Data** | `0x1020` | `0x6000_1020` | 12 B | start / length / plugin |
| **DCD** | (none) | — | — | **Not used by Teensy.** IVT[3]=0. PJRC does all init in startup code, not via DCD. We do NOT need a DCD for a TCM-resident blink. `[C]` |
| App entry / vectors | ~`0x2000` | `0x6000_2000` | — | `ENTRY(ImageVectorTable)`; ROM jumps via IVT entry → ResetHandler |

**FCB** `[C, PJRC bootdata.c]`: tag `0x4246_4346` ("FCFB"), version `0x5601_0000`,
`sflashA1Size` for **TEENSY41 = `0x0080_0000` (8 MB)** (T4.0 = `0x0020_0000`), pageSize 256, sectorSize 4096,
read via Fast Read Quad I/O (`0xEB`). Internal 512-B field layout is RM-defined `[V]`.

**IVT** `[C, PJRC]`: header `0x4320_00D1` (tag 0xD1, len 0x0020, ver 0x43); entry=`&ResetHandler`;
reserved=0; **DCD=0**; bootdata ptr; self ptr; CSF ptr (HAB, unused); reserved=0.

**Boot Data** `[C, PJRC]`: start=`0x6000_0000`; length=`_flashimagelen` (linker symbol); plugin=0.

---

## 2. Memory map

| Region | Origin | Length | Use |
|---|---|---|---|
| **ITCM** | `0x0000_0000` | 512 K (ceiling) | Code runs here (copied from flash) `[C]` |
| **DTCM** | `0x2000_0000` | 512 K (ceiling) | `.data`/`.bss`/stack/RAM vectors `[C]` |
| **OCRAM** | `0x2020_0000` | 512 K | DMA buffers (`.bss.dma`) `[C]` |
| **FlexSPI flash** | `0x6000_0000` | ~7936 K usable (8 MB chip) | XIP NOR `[C]` |
| **ERAM (PSRAM)** | `0x7000_0000` | up to 16 MB | T4.1 external PSRAM, optional `[C]` |

**FlexRAM:** 512 KB = **16 banks × 32 KB**, each bank assignable to ITCM/DTCM/OCRAM.
The 512K ITCM and 512K DTCM figures are *linker region ceilings*, not the silicon split — the actual
split is set at startup. PJRC computes `_flexram_bank_config` (2 bits/bank: `01`=ITCM, `10`=DTCM)
from code size. `[C]`

**Stack:** `_estack = ORIGIN(DTCM) + ((16 - _itcm_block_count) << 15)`, grows down. `[C]`

**Vector table:** Cortex-M7 requires **1024-byte (0x400) alignment**. `[C]`
Word[0]=initial MSP, word[1]=reset handler (standard Cortex-M).

---

## 3. Onboard LED (Arduino pin 13)

| Property | Value | Tag |
|---|---|---|
| Pad | **GPIO_B0_03** | `[C]` |
| Mux register | `IOMUXC_SW_MUX_CTL_PAD_GPIO_B0_03` @ **`0x401F_8148`** | `[C]` ✅ verified (imxrt.h `offset148`) |
| Mux value | **`0x15`** = ALT5 (GPIO) `| 0x10` (SION) | `[C]` |
| Pad-ctl register | `IOMUXC_SW_PAD_CTL_PAD_GPIO_B0_03` @ **`0x401F_8338`**; write `DSE(7)` = `0x38` | `[C]` ✅ verified (imxrt.h `offset338`) |
| Fast/slow select | `IOMUXC_GPR_GPR27` @ `0x400A_C06C`, **bit 3** routes pad to fast **GPIO7** | `[C]` mechanism / `[V]` addr |
| GPIO instance | **GPIO7**, **bit 3** (PJRC path); slow alias is GPIO2 bit 3 | `[C]` |
| GPIO7 base | `0x4200_4000` | `[C]` |
| GDIR (direction) | base `+0x04`, set bit 3 = output | `[C]` bit / `[V]` offset |
| DR_SET (on) | base `+0x84`, write `1<<3` | `[C]` |
| DR_CLEAR (off) | base `+0x88`, write `1<<3` | `[C]` |
| DR_TOGGLE | base `+0x8C` | `[C]` |
| Clock gate | **none needed** — fast GPIO6–9 not separately CCM-gated; PJRC writes no CCGR | `[C]` |
| Polarity | active-high (DR_SET lights the LED) | `[C]` |

**Two paths:** PJRC uses **fast GPIO7** (sets `GPR26–29 = 0xFFFFFFFF` in startup, so GPR27 bit 3 → GPIO7).
Simpler alternative: target **slow GPIO2** (base `0x401B_C000`) bit 3 and skip the GPR27 write.
We will follow PJRC (GPIO7) for fidelity.

---

## 4. Minimum startup for a blink

1. **FlexRAM/TCM:** `IOMUXC_GPR_GPR17 = &_flexram_bank_config; GPR16 = 0x0020_0007; GPR14 = 0x00AA_0000;`
   (makes DTCM + stack valid). `[C]` — **required**
2. Set SP = `_estack`. `[C]`
3. Copy `.data` flash→DTCM, zero `.bss` — only if code uses initialized/zeroed globals. `[C]` — conditional
4. `IOMUXC_GPR_GPR27 |= (1<<3)` to route pin 13 to GPIO7 (or use GPIO2 and skip). `[C]`
5. Mux `GPIO_B0_03 = 0x15`, pad `= DSE(7)`, `GPIO7_GDIR |= 1<<3`, loop DR_SET/delay/DR_CLEAR/delay.

**Skippable for a blink:** DCD (none), `SCB_VTOR` (no interrupts), FPU/`CPACR` (no floats),
caches/MPU, PLL/`set_arm_clock` (ROM leaves a usable default clock), SysTick, GPIO clock-gate writes. `[C]`

> Calibrate the delay loop to the boot-default core clock (we are NOT bumping to 600 MHz for the blink).

---

## 5. Flashing

1. Build ELF (`arm-eabi`, `thumbv7em` hard-float).
2. ELF → Intel HEX: `arm-eabi-objcopy -O ihex app.elf app.hex` (via `alr exec --`).
3. Flash: `teensy_loader_cli --mcu=TEENSY41 -w -v app.hex` (`-w` waits for HalfKay; press the
   onboard button to enter programming mode). Or the Teensy Loader GUI. `[C]`
4. **Test:** our blink should replace the factory blink on the attached board.

---

## 6. Open items to verify against the RM before trusting literals

- [x] **FCB flash offset — RESOLVED 2026-06-23 (GPT + Codex, independently agree):** `0x000` for RT1062.
      Authoritative cite — RM **Rev 3 §9.6.1.2** "FlexSPI Serial NOR Flash Boot Operation": ROM expects the
      512-B FlexSPI NOR config params at **offset 0** (on `FLEXSPI_A_SS0_B`). **§9.7.1 / Table 9-36**: IVT
      offset = **`0x1000`** for FlexSPI-NOR/SEMC-NOR. **The trap:** `0x400` is the **IVT** offset for
      **SD/MMC/eSD/eMMC/SDXC and SPI-NOR/EEPROM** boot (a different field, different boot device) — NOT the
      FlexSPI-NOR FCB location. (Also: RT1170/1010 do use FCB `0x400`; old RM Rev 2 text said `0x400`.)
      → Use PJRC layout: FCB `0x6000_0000`, IVT `0x6000_1000`, boot data `0x6000_1020`.
- [x] IOMUXC `SW_MUX_CTL_PAD_GPIO_B0_03` = **`0x401F_8148`** and `SW_PAD_CTL` = **`0x401F_8338`** — VERIFIED 2026-06-23 from PJRC imxrt.h (the earlier inferred `0x401F_80BC`/`0x401F_82AC` were WRONG).
- [ ] `IOMUXC_GPR_GPR27` address (`0x400A_C06C`) and the exact bit for B0_03.
- [ ] GPIO7 register offsets (+0x04/+0x84/+0x88/+0x8C) — standard i.MX RT GPIO map, corroborated by PJRC `digital.c`.
- [ ] FlexRAM default bank split the ROM applies on RT1062.
- [ ] Winbond boot-flash exact part variant (standard `W25Q16JV-IQ/JQ` vs DTR `-IM/JM`) → match datasheet Rev G.

---

## 7. Reference document currency (checked 2026-06-23)

All current; **no updates needed** except a Winbond part-variant check:
- i.MX RT1060 RM — **rev 3 (07/2021) is newest** (NXP PCN 202109002I). Have it. ✅
- IMXRT1060CEC datasheet — rev 4 (04/2024) newest. Have it. ✅
- Cortex-M7 TRM — DDI0489F (r1p2) newest. Have it. ✅
- ARMv7-M ARM — DDI0403E.e newest. Have it. ✅
- Winbond W25Q16JV — target **Rev G (2018)**; verify standard vs `_DTR` variant on the board. ⚠
- i.MX RT1060 **Security Reference Manual** (boot-ROM internals) is **NDA-only** but **not needed** —
  the FlexSPI/FCB boot details we need are in RM rev 3's System Boot chapter.
- Optional helper: NXP "i.MX RT1060 Manufacturing User's Guide" (public) for boot-flow detail.

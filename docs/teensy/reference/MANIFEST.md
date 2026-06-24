# Reference Document Manifest — Teensy 4.1 / i.MX RT1062

All documents required to build, flash, and understand the bare-metal Ada blink.
Verified URLs (2026-06-23). NXP-gated docs are sourced from PJRC mirrors or NXP
Community attachments where the login wall blocks direct download.

## Held locally (`docs/teensy/reference/`)

| File | Document | Why | Source |
|---|---|---|---|
| `IMXRT1060RM_rev3_annotations.pdf` | i.MX RT1060 Reference Manual **rev 3** | GPIO/IOMUXC/CCM/FlexSPI registers; **System Boot** (FCB §9.6.1.2, IVT §9.7.1/Tbl 9-36) | NXP (rev 3 is newest) |
| `IMXRT1060CEC_rev4.pdf` | i.MX RT1060 Datasheet rev 4 | Electrical/timing/pinout, boot modes | NXP |
| `DDI0489F_cortex_m7_trm.pdf` | Cortex-M7 TRM (DDI0489F) | Core internals, cache, NVIC, FPU | Arm |
| `DDI0403Ee_arm_v7m_ref_manual.pdf` | ARMv7-M ARM (DDI0403E.e) | ISA, exception model, SCB/CPACR/VTOR | Arm |
| `winbond_w25q64jvxgim.pdf` | **Winbond W25Q64JV-DTR** datasheet | **The actual 8 MB QSPI boot flash on the T4.1** (marking W25Q64JVXGIM) | pjrc.com |
| `MCUX_Flashloader_Reference_Manual.pdf` | NXP MCUX Flashloader RM | FlexSPI Configuration Block layout (§8.2.1, Table 8-2) cited by the FCB | NXP Community |
| `iMXRT1060_Manufacturing_Users_Guide.pdf` | i.MX RT1060 Mfg User's Guide | Boot flow / flashloader / serial download | NXP Community |
| `teensy41_pinout_card_front.pdf` / `_back.pdf` | Teensy 4.1 pinout cards (rev 4) | Pin↔GPIO mapping (pin 13 = GPIO_B0_03) | pjrc.com |
| `teensy41_schematic.png` | Teensy 4.1 schematic | LED wiring, QSPI flash wiring, power | pjrc.com |
| `IMXRT1060CE_errata.pdf` | i.MX RT1060 chip errata (silicon B) | Known HW bugs/workarounds (FlexSPI/cache edge cases) | mirror (NXP `_B.pdf` CDN-gated) |
| `pjrc_teensy4/*.c,*.ld` | PJRC `cores/teensy4` boot sources | Verbatim porting template (bootdata.c, linker, startup.c) | github PaulStoffregen/cores |
| `winbond_w25q16_WRONG_PART_not_on_T41.pdf` | ~~W25Q16 (2 MB)~~ | **NOT the board's chip** — kept only to avoid re-downloading the wrong part | (superseded) |

## Correction recorded

The originally-downloaded **Winbond W25Q16 (2 MB)** datasheet is the **wrong part**. The
Teensy 4.1 carries a **Winbond W25Q64JV-DTR (8 MB / 64 Mbit)**, confirmed by the PJRC store
page and consistent with the FCB `sflashA1Size = 0x00800000`. The correct datasheet is now held.

## Tools / pages (not files)

- Teensy 4.1 product page: <https://www.pjrc.com/store/teensy41.html>
- `teensy_loader_cli`: <https://github.com/PaulStoffregen/teensy_loader_cli> — installed via `brew install teensy_loader_cli`.

# Teensy 4.1 — Rust Notes (forward-looking)

We repeat this exercise in Rust after the Ada blink works. The **hardware** facts in
`HARDWARE_NOTES.md` carry over verbatim — only the runtime/toolchain layer differs. This file maps
what we built in Ada to the existing Rust ecosystem so the Rust effort reuses the expensive parts.

## Ecosystem (mature — solves the hard parts for us)

| Crate | Role | Maps to our Ada work |
|---|---|---|
| `teensy4-rs` (mciantyre) | Board crate / examples (`blocking_led`) | The whole strawman |
| `imxrt-rt` | Runtime + linker; copies flash→TCM before `main`; enforces 1024-B vector align | `crt0.S` + `link.ld` + startup |
| `imxrt-boot-gen` | Generates the **FlexSPI FCB** as structured data | Our hand-authored FCB boot section |
| `teensy4-fcb` | Prebuilt `static FLEXSPI_CONFIGURATION_BLOCK` for Teensy | The FCB bytes |
| `imxrt-ral` / `imxrt-hal` | Register access layer / HAL | Our register pokes / future HAL |
| `teensy4-bsp` (`board::led`) | LED helper (pad B0_03) | Our GPIO7 blink |

Toolchain: `thumbv7em-none-eabihf`; ELF → `objcopy -O ihex` → `teensy_loader_cli --mcu=TEENSY41`.
Same flashing path as Ada.

## Notable Rust-vs-Ada deltas to revisit

- Rust `imxrt-rt` defaults to **load-from-flash, run-from-TCM** (text→ITCM, data→DTCM), matching PJRC.
- `teensy4-fcb` ships a **2 MB** flash-size window (`0x0020_0000`) tuned for T4.0; for T4.1 (8 MB)
  PJRC's FCB uses `0x0080_0000`. Pick the right `sflashA1Size` per board.
- Rust BSP `board::led` takes a `gpio2` handle but drives the same pad B0_03 — confirm whether it
  uses slow GPIO2 or fast GPIO7 (PJRC uses GPIO7).
- Tasking: the Ada side targets **Jorvik** for the real app; the Rust side would use `embassy`/RTIC —
  note the analyzability trade-off when we compare.

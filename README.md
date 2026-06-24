# teensy_strawman

A bare-metal **Ada 2022** project that establishes a working runtime and build
configuration for the **Teensy 4.1** development board (NXP i.MX RT1062,
ARM Cortex-M7). It starts as a minimal LED blink — proving the boot, flash, and
runtime chain end-to-end on real hardware — and is the foundation for a custom
**Ravenscar/Jorvik (light-tasking)** runtime intended for contribution upstream.

> This is the Ada strawman. A Rust counterpart (`teensy_strawman_rust`) mirrors
> it to compare the two toolchains on identical hardware.

## Status

| Stage | State |
|-------|-------|
| ZFP (no-tasking) LED blink | ✅ **Proven on hardware** — boots from QSPI flash, runs from ITCM, blinks pin 13 |
| Light-tasking / Jorvik runtime | 🚧 In progress on branch `feat/imxrt1062-tasking-runtime` |

The blink intentionally runs at the boot-ROM default clock with a calibrated
busy-wait — fast enough to visibly differ from the factory blink. Exact,
clock-accurate timing arrives with the light-tasking runtime and `Ada.Real_Time`.

## Hardware

- **Board:** PJRC Teensy 4.1
- **MCU:** NXP i.MX RT1062 — ARM Cortex-M7, double-precision FPU
- **Boot flash:** Winbond W25Q64JV-DTR (8 MB QSPI NOR), executed/loaded via FlexSPI
- **LED:** onboard, Arduino pin 13 → pad `GPIO_B0_03` → fast `GPIO7` bit 3

## Requirements

- [Alire](https://alire.ada.dev) (`alr`) — drives the build and selects the toolchain
- `gnat_arm_elf` (GNAT FSF ARM cross-compiler) and the `light-cortex-m7df` runtime
  — installed automatically by Alire
- [`teensy_loader_cli`](https://github.com/PaulStoffregen/teensy_loader_cli)
  (`brew install teensy_loader_cli` on macOS) — for flashing

## Build & flash

All builds go through `alr` so the cross toolchain and runtime are configured
automatically. The `Makefile` wraps the common steps:

```sh
make            # build the ELF
make hex        # build + generate the Intel HEX image
make burn       # build + hex + flash to the board (press the onboard button)
make size       # report image section sizes
make help       # list all targets
```

To flash: run `make burn` and press the Teensy's onboard button when prompted;
the loader programs the board and it begins running immediately.

## Project layout

```
teensy_strawman/
├── Makefile                  build / hex / burn / size / clean / help
├── alire.toml                Alire crate (cross toolchain)
├── teensy_strawman.gpr       GPR project (arm-eabi, light-cortex-m7df runtime)
├── teensy41.ld               linker: FlexSPI boot headers + ITCM/DTCM memory map
├── src/
│   ├── teensy_strawman.adb   the blink (main)
│   ├── registers.ad[bs]      memory-mapped register access (verified addresses)
│   ├── last_chance_handler.* ZFP last-chance handler
│   └── boot/
│       ├── crt0.S            startup: FlexRAM, stack, .data/.bss, enter main
│       └── teensy_boot.c     FCB / IVT / boot data (verbatim PJRC)
├── docs/teensy/              HARDWARE / ADA_RUNTIME / RUST notes + reference MANIFEST
└── exports/                  design-review packages
```

## How it works (briefly)

1. The i.MX RT boot ROM reads the **FlexSPI Configuration Block** at flash offset
   `0x000`, then the **Image Vector Table** at `0x1000`, and jumps to `ResetHandler`.
2. `crt0.S` partitions FlexRAM (so DTCM/stack are valid), copies code into ITCM and
   data into DTCM, zeroes `.bss`, routes pads to the fast GPIO block, and enters the
   Ada program.
3. The Ada `main` configures pad `GPIO_B0_03` as an output and toggles `GPIO7` bit 3.

See `docs/teensy/HARDWARE_NOTES.md` and `docs/teensy/ADA_RUNTIME_NOTES.md` for the
fully cited details (every load-bearing value is traced to the i.MX RT1060
Reference Manual rev 3 or PJRC's `imxrt.h`).

## Roadmap

1. ✅ ZFP blink — de-risk the boot/flash/runtime chain (done).
2. 🚧 Custom **light-tasking (Ravenscar/Jorvik)** runtime for the i.MX RT1062 via
   the `bb-runtimes` pipeline, published as an Alire crate — and contributed upstream.
3. A periodic-task blink with exact `Ada.Real_Time` timing.
4. Graft the hybrid (DDD/Clean/Hex) architecture to seed `hybrid_teensy_app_ada`.

## Attribution

This project incorporates and derives from PJRC's Teensyduino Core
(boot data, linker script, and startup). See **[NOTICE](NOTICE)** for details.
NXP/ARM reference documents are not redistributed; see
`docs/teensy/reference/MANIFEST.md` for sources.

## License

BSD 3-Clause — see **[LICENSE](LICENSE)**. Third-party components retain their
own (permissive) licenses as described in **[NOTICE](NOTICE)**.

## AI Assistance & Authorship

This project was developed by **Michael Gardner (A Bit of Help, Inc.)** with the
assistance of AI coding tools (Anthropic's Claude, via Claude Code). All
engineering decisions, reviews, and the final implementation are the author's
responsibility; AI was used as a tool for research, drafting, and verification.
Hardware facts were cross-checked against vendor documentation, and the result
was validated on physical hardware.

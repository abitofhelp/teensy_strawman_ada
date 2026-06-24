# Makefile - teensy_strawman
# Build and flash the bare-metal Ada blink to a Teensy 4.1 (i.MX RT1062).
#
# All builds go through Alire (`alr`) so the cross toolchain (gnat_arm_elf) and
# the bare-metal runtime (light-cortex-m7df) are selected automatically.  Cross
# binutils are invoked via `alr exec --` for the same reason.
#
# Common usage:
#   make            # build the ELF
#   make hex        # build + generate the Intel HEX image
#   make burn       # build + hex + flash to the board (press the onboard button)
#   make size       # report image section sizes
#   make clean      # remove build artifacts
#   make help       # list all targets

CRATE   := teensy_strawman
ELF     := bin/$(CRATE)
HEX     := bin/$(CRATE).hex
MCU     := TEENSY41

OBJCOPY := alr exec -- arm-eabi-objcopy
SIZE    := alr exec -- arm-eabi-size

.DEFAULT_GOAL := build
.PHONY: build hex burn flash size clean help

build: ## Build the ELF (alr build)
	alr build

hex: build ## Build and generate the Intel HEX image
	$(OBJCOPY) -O ihex $(ELF) $(HEX)
	@echo "HEX image ready: $(HEX)"

burn: hex ## Build, make HEX, and flash to the board (press the onboard button)
	@echo ">>> Flashing $(MCU): press the Teensy onboard button when prompted..."
	teensy_loader_cli --mcu=$(MCU) -w -v $(HEX)

flash: burn ## Alias for 'burn'

size: build ## Report image section sizes
	$(SIZE) $(ELF)

clean: ## Remove build artifacts (obj/, bin/)
	-alr clean
	rm -rf obj bin

help: ## List available targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) \
	  | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-8s\033[0m %s\n", $$1, $$2}'

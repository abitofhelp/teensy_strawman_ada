--  Registers - minimal memory-mapped register access for i.MX RT1062.
--
--  All addresses verified 2026-06-23 against PJRC imxrt.h for Teensy 4.1
--  (GPIO7 base 0x42004000; IOMUXC base 0x401F8000, pad mux @ +0x148, pad-ctl
--  @ +0x338).  See docs/teensy/HARDWARE_NOTES.md.

with Interfaces; use Interfaces;

package Registers
  with Preelaborate, No_Elaboration_Code_All
is
   --  Pad GPIO_B0_03 (Arduino pin 13) configuration registers.
   IOMUXC_SW_MUX_CTL_PAD_GPIO_B0_03 : constant Unsigned_32 := 16#401F_8148#;
   IOMUXC_SW_PAD_CTL_PAD_GPIO_B0_03 : constant Unsigned_32 := 16#401F_8338#;

   --  Fast GPIO7 (pad B0_03 is bit 3 when routed via IOMUXC_GPR_GPR27).
   GPIO7_GDIR     : constant Unsigned_32 := 16#4200_4004#;  --  direction
   GPIO7_DR_SET   : constant Unsigned_32 := 16#4200_4084#;  --  atomic set
   GPIO7_DR_CLEAR : constant Unsigned_32 := 16#4200_4088#;  --  atomic clear

   procedure Write (Address : Unsigned_32; Value : Unsigned_32)
     with Inline_Always;
   function Read (Address : Unsigned_32) return Unsigned_32
     with Inline_Always;
   procedure Set_Bits (Address : Unsigned_32; Mask : Unsigned_32)
     with Inline_Always;

end Registers;

--  teensy_strawman - bare-metal LED blink on a Teensy 4.1 (i.MX RT1062).
--
--  Toggles the onboard LED (Arduino pin 13 = pad GPIO_B0_03 -> fast GPIO7 bit 3)
--  at roughly a 0.5 s period, so it visibly differs from the 1 s factory blink.
--  Runs on the GNAT light-cortex-m7df (ZFP) runtime - no tasking, no heap.
--
--  Startup (FlexRAM partition, stack, .data/.bss init, fast-GPIO routing) is done
--  in crt0.S before this procedure is reached.  See docs/teensy/ADA_RUNTIME_NOTES.md.

pragma Restrictions (No_Exception_Propagation);

with Interfaces; use Interfaces;
with Registers;  use Registers;

with Last_Chance_Handler;
pragma Unreferenced (Last_Chance_Handler);  --  force into the link closure

procedure Teensy_Strawman is

   LED      : constant Unsigned_32 := 2 ** 3;   --  GPIO7 bit 3 = pin 13
   Mux_GPIO : constant Unsigned_32 := 16#15#;   --  ALT5 (GPIO) or SION (0x10)
   Pad_DSE7 : constant Unsigned_32 := 16#38#;   --  IOMUXC_PAD_DSE(7) = 7 << 3

   --  Half-period busy-wait at the boot-ROM default core clock (we do not start
   --  the PLL).  The exact rate is unimportant; it only needs to be visibly faster
   --  than the 1 s factory blink.  ~16M iterations gives roughly a 0.5 s period.
   --  (For an exact period, use the light-tasking/Jorvik runtime + a hardware timer.)
   Half_Period : constant Natural := 16_000_000;

   procedure Busy_Wait (Iterations : Natural) is
      Sink : Unsigned_32 := 0 with Volatile;  --  Volatile defeats the optimiser
   begin
      for I in 1 .. Iterations loop
         Sink := Sink + 1;
      end loop;
   end Busy_Wait;

begin
   --  Configure pad GPIO_B0_03 as a GPIO output.
   Write (IOMUXC_SW_MUX_CTL_PAD_GPIO_B0_03, Mux_GPIO);
   Write (IOMUXC_SW_PAD_CTL_PAD_GPIO_B0_03, Pad_DSE7);
   Set_Bits (GPIO7_GDIR, LED);                       --  direction = output

   loop
      Write (GPIO7_DR_SET,   LED);                   --  LED on
      Busy_Wait (Half_Period);
      Write (GPIO7_DR_CLEAR, LED);                   --  LED off
      Busy_Wait (Half_Period);
   end loop;
end Teensy_Strawman;

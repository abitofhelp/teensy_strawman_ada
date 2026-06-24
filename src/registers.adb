with System;
with System.Storage_Elements; use System.Storage_Elements;

package body Registers is

   function Reg (Address : Unsigned_32) return System.Address is
     (To_Address (Integer_Address (Address)));

   procedure Write (Address : Unsigned_32; Value : Unsigned_32) is
      R : Unsigned_32 with Import, Volatile, Address => Reg (Address);
   begin
      R := Value;
   end Write;

   function Read (Address : Unsigned_32) return Unsigned_32 is
      R : Unsigned_32 with Import, Volatile, Address => Reg (Address);
   begin
      return R;
   end Read;

   procedure Set_Bits (Address : Unsigned_32; Mask : Unsigned_32) is
   begin
      Write (Address, Read (Address) or Mask);
   end Set_Bits;

end Registers;

--  Last_Chance_Handler - required by the ZFP (light) runtime.  With
--  No_Exception_Propagation, a failed run-time check or explicit raise lands
--  here instead of unwinding.  For the strawman we simply halt.

with System;

package Last_Chance_Handler
  with No_Elaboration_Code_All
is
   procedure Last_Chance_Handler (Msg : System.Address; Line : Integer)
     with Export, Convention => C,
          External_Name => "__gnat_last_chance_handler", No_Return;
end Last_Chance_Handler;

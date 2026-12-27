// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

module array_method_slice_sub;
  int x = 1;
endmodule

module t;
  array_method_slice_sub u_arr[2] ();
  int r;
  initial begin
    // A range of instances cannot be the scope of a dotted reference
    r = u_arr[0:1].x;
    // The array that a slice selects from is not declared
    r = nosuch[1:2].sum();
  end
endmodule

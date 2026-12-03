// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class Cls;
  randc bit [4:0] arr[4];
  randc bit [4:0] grid[3][3];
  randc bit [6:0] rc;
  rand bit [6:0] r;

  constraint c_arr {unique {arr};}  // Bad, no unique on randc
  constraint c_row {foreach (grid[i]) unique {grid[i]};}  // Bad
  constraint c_scalar {unique {r, rc};}  // Bad
  constraint c_elem {unique {arr[1], r};}  // Bad
endclass

module t;
endmodule

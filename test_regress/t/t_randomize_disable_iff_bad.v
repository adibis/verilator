// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class Cls;
  rand int x;
  rand int y;
endclass

module t (
    input clk
);
  Cls c = new;
  int v;

  default disable iff (c.randomize(
      x
  ) == 0);

  assert property (@(posedge clk) v == 0);
endmodule

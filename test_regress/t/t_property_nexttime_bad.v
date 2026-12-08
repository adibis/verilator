// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

module t (
    input clk
);
  int cyc;
  bit a, b;

  assert property (@(posedge clk) a |-> nexttime [cyc] b);
  assert property (@(posedge clk) a |-> nexttime [-1] b);
  assert property (@(posedge clk) a |-> nexttime [1'bx] b);
  assert property (@(posedge clk) a |-> nexttime [1.5] b);

endmodule

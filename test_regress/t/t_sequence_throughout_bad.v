// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

module t (
    input clk
);
  logic a, b, c, x;

  sequence s_seq; a ##1 b; endsequence
  sequence s_bool; a; endsequence
  let l_and = a && b;

  default clocking cb @(posedge clk);
  endclocking

  // The guard of throughout is an expression, not a sequence (IEEE 1800-2023 16.9.9).
  assert property (x |-> ((a and b) throughout c));
  assert property (x |-> ((a or b) throughout c));
  assert property (x |-> ((a ##1 b) throughout c));
  assert property (x |-> (s_seq throughout c));
  assert property (x |-> (s_bool throughout c));
  // A let instance is an expression.
  assert property (x |-> (l_and throughout c));

endmodule

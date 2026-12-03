// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

module t;
  typedef int da_t[];
  typedef byte q_t[$];
  typedef da_t da2_t;

  int x;

  initial begin
    x = $size(da_t);
    x = $high(q_t);
    x = $right(da2_t);
  end
endmodule

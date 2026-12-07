// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

module t;
  int nx, nz;
  initial begin
    randsequence(main)
      main : z | rand join x y;
      x : { nx++; break; };
      y : { };
      z : { nz++; };
    endsequence
  end
endmodule

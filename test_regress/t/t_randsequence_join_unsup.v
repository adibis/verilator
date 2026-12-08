// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

module t;
  int b = -3;
  int gp, gq;
  initial begin
    randsequence(main)
      main : rand join p(b) q;
      void p(int v) : { gp = v; };
      q : { gq = 1; };
    endsequence
  end
endmodule

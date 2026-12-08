// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// Generated randcase and randsequence variables give no lint warnings
module t;
  int n;
  int na;
  int nb;
  int nc;
  initial begin
    randcase
      1: n = 1;
      2: n = 2;
    endcase
    `checkd(n > 0, 1'b1);
    randsequence(main)
      main : rand join x c;
      x : a | b;
      a : { na++; };
      b : { nb++; };
      c : { nc++; };
    endsequence
    `checkd(na + nb, 1);
    `checkd(nc, 1);
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

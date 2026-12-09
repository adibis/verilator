// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// A size query in a constraint guarded off or disabled leaves the array size unchanged
module t;
  typedef int da_t[];

  class GuardSize;
    rand da_t v;
    bit en;
    constraint g {if (en) $size(v) == 7;}
    constraint d {$size(v) == 5;}
  endclass

  initial begin
    GuardSize g;
    int ok;
    g = new;
    g.v = new[2];
    g.d.constraint_mode(0);
    repeat (10) begin
      ok = g.randomize();
      `checkd(ok, 1);
      `checkd(g.v.size(), 2);
      ok = g.randomize() with {en -> $high(v) == 4;};
      `checkd(ok, 1);
      `checkd(g.v.size(), 2);
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

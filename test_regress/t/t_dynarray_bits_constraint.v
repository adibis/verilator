// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// A size query in a constraint guarded off leaves the array size unchanged
module t;
  typedef bit [4:0] q5_t[$];

  class GuardBits;
    rand q5_t v;
    bit en;
    constraint g {en -> $bits(v) == 25;}
  endclass

  initial begin
    GuardBits g;
    int ok;
    g = new;
    g.v = '{1, 2};
    repeat (10) begin
      ok = g.randomize();
      `checkd(ok, 1);
      `checkd(g.v.size(), 2);
      ok = g.randomize() with {en -> $bits(v) == 15;};
      `checkd(ok, 1);
      `checkd(g.v.size(), 2);
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

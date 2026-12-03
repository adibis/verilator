// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// A disable soft of a static rand array whose rand_mode is off removes the soft constraint that
// reads one of its elements
class StaticSoft;
  static rand bit [6:0] select[2];
  rand bit [6:0] y;
  constraint preferred {soft y == select[1];}
  constraint remove_preference {disable soft select;}
endclass

module t;
  initial begin
    automatic StaticSoft ss = new;
    automatic int ok;
    automatic bit [127:0] seen = 0;
    StaticSoft::select[1] = 7'd9;
    StaticSoft::select.rand_mode(0);
    repeat (20) begin
      ok = ss.randomize();
      `checkd(ok, 1);
      `checkd(StaticSoft::select[1], 9);
      seen[ss.y] = 1'b1;
    end
    `checkd($countones(seen) > 1, 1);

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

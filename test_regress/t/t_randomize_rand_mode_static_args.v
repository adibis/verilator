// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// randomize() with arguments next to a read of a static rand array whose rand_mode is off keeps
// an unlisted static rand array
class ArgsPin;
  static rand bit [6:0] a[2];
  static rand bit [6:0] b[2];
  rand bit [6:0] x;
  constraint c {
    x == a[1];
    b[0] != 7'd0;
  }
endclass

module t;
  initial begin
    automatic ArgsPin o = new;
    ArgsPin::a = '{7'd1, 7'd2};
    ArgsPin::b = '{7'd3, 7'd4};
    ArgsPin::a.rand_mode(0);
    repeat (5) begin
      if (o.randomize(x) == 1) `checkd(o.x, 2);
      `checkd(ArgsPin::b[0], 3);
      `checkd(ArgsPin::b[1], 4);
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

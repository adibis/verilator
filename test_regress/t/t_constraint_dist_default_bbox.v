// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// With --bbox-unsup, a dist item whose range is unsupported holds no value.  It is not a default
// item, so a zero-weight default item excludes the values that it would hold.

class C;
  rand bit [7:0] x;
  constraint c {
    x dist {
      [8'd10 +/- 8'd2] :/ 1,
      8'd7 := 1,
      [8'd50 +%- 8'd5] := 1,
      [8'd90 +/- 8'd1],
      default :/ 0
    };
  }
endclass

module t;
  initial begin
    C c;
    int randomize_result;
    c = new;
    repeat (20) begin
      randomize_result = c.randomize();
      `checkd(randomize_result, 1);
      `checkd(c.x, 7);
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

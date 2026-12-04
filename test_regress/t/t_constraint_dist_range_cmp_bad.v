// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// A constant compare of the user's on the line of a dist range still warns
class C;
  localparam bit [63:0] LO = 64'hffff_ffff_ffff_fff0;
  localparam bit [63:0] HI = 64'hffff_ffff_ffff_ffff;
  rand bit [6:0] x;
  rand bit [63:0] y;
  bit [6:0] hi_val = 7'd5;
  // verilog_format: off
  constraint c {x dist {[7'd0 : hi_val] :/ 1};} function bit lo_ok(); return x >= 7'd0; endfunction
  constraint d {y dist {[LO : HI] := 1};} function bit hi_ok(); return y <= HI; endfunction
  // verilog_format: on
endclass

module t;
  initial begin
    automatic C o = new;
    void'(o.randomize());
    if (!o.lo_ok() || !o.hi_ok()) $stop;
  end
endmodule

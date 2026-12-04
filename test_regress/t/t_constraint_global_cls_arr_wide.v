// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// Constraints on members of the objects in fixed arrays of more than 16 rand class
// handles, with zero-based, offset and descending index ranges.

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0)
// verilog_format: on

class Sub;
  rand bit [6:0] x;
endclass

class Holder;
  rand Sub h20[20];
  rand Sub hoff[5:24];
  rand Sub hdesc[19:0];
  rand Sub h17[17];
  rand bit [3:0] y;
  constraint c {
    h20[0].x == 7'd5;
    h20[19].x == 7'(y);
    hoff[5].x == 7'd6;
    hoff[24].x == 7'(y) + 7'd1;
    hdesc[0].x == 7'd7;
    hdesc[19].x == 7'(y) + 7'd2;
    h17[3].x == 7'd8;
    h17[16].x == 7'(y) + 7'd3;
    foreach (h20[i]) h20[i].x < 7'd100;
  }
  function new;
    foreach (h20[i]) h20[i] = new;
    foreach (hoff[i]) hoff[i] = new;
    foreach (hdesc[i]) hdesc[i] = new;
    foreach (h17[i]) h17[i] = new;
  endfunction
endclass

module t;
  initial begin
    Holder o;
    int ok;
    o = new;
    repeat (5) begin
      ok = o.randomize();
      `checkd(ok, 1);
      `checkd(o.h20[0].x, 7'd5);
      `checkd(o.h20[19].x, 7'(o.y));
      `checkd(o.hoff[5].x, 7'd6);
      `checkd(o.hoff[24].x, 7'(o.y) + 7'd1);
      `checkd(o.hdesc[0].x, 7'd7);
      `checkd(o.hdesc[19].x, 7'(o.y) + 7'd2);
      `checkd(o.h17[3].x, 7'd8);
      `checkd(o.h17[16].x, 7'(o.y) + 7'd3);
      foreach (o.h20[i]) if (o.h20[i].x >= 7'd100) `stop;
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

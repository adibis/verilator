// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// randomize() called from always_ff on an object whose rand class handles are set where they
// are declared; randomize() never assigns the handles themselves

class Tip;
  rand bit [2:0] w;
  int npre;
  function void pre_randomize();
    ++npre;
  endfunction
endclass

class Leaf;
  rand bit [3:0] v;
  rand Tip t = new;
  int npre;
  constraint c_v {v > 4'd2;}
  function void pre_randomize();
    ++npre;
  endfunction
endclass

class Item;
  rand bit [6:0] x;
  rand Leaf m = new;
  rand Leaf g = new;
  constraint c_x {x < 7'd50;}
  constraint c_g {g.v < 4'd9;}
endclass

module t (
    input clk
);
  Item o;
  int cyc = 0;

  initial o = new;

  always_ff @(posedge clk) begin
    automatic int ok = o.randomize();
    `checkd(ok, 1);
    if (o.x >= 7'd50 || o.m.v <= 4'd2 || o.g.v <= 4'd2 || o.g.v >= 4'd9) `stop;
    cyc <= cyc + 1;
    if (cyc == 9) begin
      `checkd(o.m.npre, 10);
      `checkd(o.g.npre, 10);
      `checkd(o.m.t.npre, 10);
      $write("*-* All Finished *-*\n");
      $finish;
    end
  end
endmodule

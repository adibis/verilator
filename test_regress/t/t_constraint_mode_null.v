// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// A disabled constraint referencing members of a null rand handle does not
// stop randomize() or write the object the handle referred to before (IEEE 1800-2023 18.9).

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0)
// verilog_format: on

class Sub;
  rand bit en;
  rand bit [2:0] v;
  randc bit [1:0] c;
  rand bit [3:0] a[4];
  rand bit [1:0] i;
endclass

class Holder;
  rand bit [4:0] x;
  rand Sub s;
  constraint c_en {s.en -> x == 5'd3;}
  constraint c_v {x == 5'(s.v) + 5'd2;}
  constraint c_c {s.c != 2'd0;}
  constraint c_a {s.a[s.i] == 4'd9;}
endclass

class Leaf;
  rand bit [4:0] v;
endclass

class Mid;
  rand Leaf l;
endclass

class Outer;
  rand bit [4:0] x;
  rand Mid m;
  constraint c {x == m.l.v;}
endclass

module t;
  initial begin
    Holder o;
    int ok;
    o = new;
    o.constraint_mode(0);
    repeat (3) begin
      ok = o.randomize();
      `checkd(ok, 1);
    end
    o.s = new;
    o.s.v = 3'd5;
    o.s.v.rand_mode(0);
    o.constraint_mode(1);
    repeat (5) begin
      ok = o.randomize();
      `checkd(ok, 1);
      `checkd(o.x, 5'd7);
      `checkd(o.s.en, 1'b0);
      `checkd(o.s.a[o.s.i], 4'd9);
    end
    o.constraint_mode(0);
    o.s = null;
    ok = o.randomize();
    `checkd(ok, 1);
  end

  initial begin
    Outer o;
    int ok;
    o = new;
    o.c.constraint_mode(0);
    ok = o.randomize();
    `checkd(ok, 1);
    o.m = new;
    ok = o.randomize();
    `checkd(ok, 1);
    o.m.l = new;
    o.c.constraint_mode(1);
    repeat (5) begin
      ok = o.randomize();
      `checkd(ok, 1);
      `checkd(o.x, o.m.l.v);
    end
  end

  initial begin
    Holder o;
    Sub a, b;
    int ok;
    o = new;
    a = new;
    b = new;
    o.s = a;
    ok = o.randomize();
    `checkd(ok, 1);
    a.v = 3'd6;
    a.i = 2'd1;
    o.s = null;
    o.constraint_mode(0);
    repeat (3) begin
      ok = o.randomize();
      `checkd(ok, 1);
    end
    `checkd(a.v, 3'd6);
    `checkd(a.i, 2'd1);
    o.s = b;
    o.constraint_mode(1);
    ok = o.randomize();
    `checkd(ok, 1);
    `checkd(o.x, 5'(b.v) + 5'd2);
    `checkd(a.v, 3'd6);
  end

  initial begin
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

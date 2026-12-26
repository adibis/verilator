// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define check_range(gotv,minv,maxv) do if ((gotv) < (minv) || (gotv) > (maxv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d-%0d\n", `__FILE__,`__LINE__, (gotv), (minv), (maxv)); `stop; end while(0);
// verilog_format: on

class SimpleRandClass;
  rand bit [7:0] value;
  constraint value_con {value > 0 && value < 200;}
  function new();
  endfunction
endclass

module t;
  // A disabled constraint reading members of a null rand handle does not stop randomize() or
  // write the object the handle referred to before (IEEE 1800-2023 18.9)
  class Sub;
    typedef struct {
      rand bit [6:0] f;
      rand bit [6:0] g;
    } st_t;
    rand bit en;
    rand bit [2:0] v;
    randc bit [1:0] c;
    rand bit [3:0] a[4];
    rand bit [1:0] i;
    rand st_t st;
  endclass

  class Holder;
    rand bit [4:0] x;
    rand Sub s;
    constraint c_en {s.en -> x == 5'd3;}
    constraint c_v {x == 5'(s.v) + 5'd2;}
    constraint c_c {s.c != 2'd0;}
    constraint c_a {s.a[s.i] == 4'd9;}
    constraint c_st {s.st.f != 7'd0;}
  endclass

  initial begin : disabled_null_member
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

  initial begin : null_after_set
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
    a.st = '{7'd5, 7'd6};
    o.s = null;
    o.constraint_mode(0);
    repeat (3) begin
      ok = o.randomize();
      `checkd(ok, 1);
    end
    `checkd(a.v, 3'd6);
    `checkd(a.i, 2'd1);
    `checkd(a.st.f, 7'd5);
    `checkd(a.st.g, 7'd6);
    o.s = b;
    o.constraint_mode(1);
    ok = o.randomize();
    `checkd(ok, 1);
    `checkd(o.x, 5'(b.v) + 5'd2);
    `checkd(a.v, 3'd6);
  end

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

  initial begin : disabled_null_chain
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

  // A guard computed before the solve that is false keeps a null rand handle unread
  // (IEEE 1800-2023 18.5.12)
  class Arr;
    rand bit [3:0] a[2];
  endclass

  class Guarded;
    rand bit [4:0] x;
    rand Leaf h;
    rand Arr ar;
    bit en;
    constraint c_if_else {
      if (!en) x < 5'd4;
      else h.v dist {5'd9 := 1};
    }
    constraint c_implication {en -> h.v != 5'd10;}
    constraint c_if {if (en) foreach (ar.a[i]) ar.a[i] < 4'd5;}
    constraint c_else {if (!en) {} else h.v != 5'd11;}
  endclass

  initial begin : guarded_null_member
    Guarded o;
    int ok;
    o = new;
    repeat (3) begin
      ok = o.randomize();
      `checkd(ok, 1);
      `checkd(o.x < 5'd4, 1);
    end
    o.h = new;
    o.ar = new;
    o.en = 1;
    repeat (3) begin
      ok = o.randomize();
      `checkd(ok, 1);
      `checkd(o.h.v, 5'd9);
      `checkd(o.ar.a[0] < 4'd5 && o.ar.a[1] < 4'd5, 1);
    end
  end

  SimpleRandClass obj;
  int rand_result;

  initial begin
    obj = null;
    rand_result = obj.randomize();
    `checkd(rand_result, 0);

    obj = new();
    rand_result = obj.randomize();
    `checkd(rand_result, 1);
    `check_range(obj.value, 1, 199);

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

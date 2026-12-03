// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class Item;
  rand bit [6:0] val;
endclass

class Hold;
  rand Item h;
endclass

typedef struct {
  Item p;
  rand bit [4:0] a;
} st_t;

class Guard;
  rand Item h;
  Item t;
  rand bit [14:0] x;
  constraint c_if {if (h != null) h.val < 5;}
  constraint c_impl {(h == t) -> x < 100;}
  function new();
    h = new;
  endfunction
endclass

class Selects;
  rand Item h;
  Item t[3:1];
  Item ta[int];
  rand Hold o;
  rand st_t st;
  Item s;
  constraint c_fixed {h == t[2];}
  constraint c_assoc {h == ta[-2];}
  constraint c_nested {o.h == s;}
  constraint c_field {st.p == s;}
endclass

class Exprs;
  rand Item h;
  rand bit [3:0] x;
  Item t[3:1];
  int j = 1;
  constraint c {if (null != h) h == t[j + 1];}
  constraint cx {x < (j > 0 ? 4'd9 : 4'd3);}
endclass

class Calls;
  rand Item h;
  rand bit [3:0] x;
  Item s;
  Item t[3];
  bit sel = 1;
  int j = 1;
  int ia[3] = '{1, 0, 2};
  constraint c_call {if (h == get()) x < 9;}
  constraint c_state_arg {if (h == at(j)) x != 6;}
  constraint c_with {if (h == t[(ia.sum() with (item)) % 3]) x != 7;}
  constraint c_cond {if (h == (sel ? s : t[2])) x > 1;}
  constraint c_index {if (h == t[idx() + 0]) x != 5;}
  function Item get();
    return s;
  endfunction
  function int idx();
    return 1;
  endfunction
  function Item at(int i);
    return t[i];
  endfunction
endclass

class Pair;
  rand Item h;
  rand bit [1:0] k;
  Hold holds[2];
  rand Item o;
  rand st_t st;
  st_t sts[2];
  rand bit [1:0] ra[2];
  Item t[4];
  constraint c {if (h == holds[k[0]].h) k < 3;}
  constraint c_sel {
    if (h == t[o.val[1:0]]) k < 3;
    if (h == t[st.a[1:0]]) k < 3;
    if (h == sts[k[0]].p) k < 3;
    if (h == t[ra[1]]) k < 3;
  }
  constraint c_arg {if (same(h)) k < 2;}
  constraint c_rand_arg {if (h == pick(k)) k < 1;}
  function bit same(Item o);
    return o == null;
  endfunction
  function Item pick(bit [1:0] i);
    return null;
  endfunction
endclass

class Node;
  rand bit [7:0] v;
  rand Node next;
  rand Item q[2];
  Hold holds[2];
  constraint c_next {if (next != null) next.v > v;}
  constraint c_q {if (q[0] != null) v < 9;}
  constraint c_more {
    if (next.next != null) v < 8;
    if (holds[v[0]].h != null) v < 7;
  }
endclass

class Frozen;
  rand Item h;
  rand bit [3:0] x;
  constraint c {if (h != null) x < 5;}
endclass

class Whole;
  rand Item h;
  constraint c {if (h != null) h.val < 5;}
endclass

class Outer;
  rand Frozen fr;
  rand bit [3:0] y;
  constraint c {if (fr != null) y < 3;}
endclass

module t;
  initial begin
    begin
      automatic Guard g = new;
      automatic int ok;
      automatic int seen_big = 0;
      automatic int seen_val = 0;
      repeat (20) begin
        ok = g.randomize();
        `checkd(ok, 1);
        `checkd(g.h.val < 5, 1);
        if (g.x >= 100) seen_big = 1;
      end
      `checkd(seen_big, 1);
      g.t = g.h;
      repeat (20) begin
        ok = g.randomize();
        `checkd(ok, 1);
        `checkd(g.x < 100, 1);
        if (g.h.val != 0) seen_val = 1;
      end
      `checkd(seen_val, 1);
    end
    begin
      automatic Selects r = new;
      automatic int ok;
      r.h = new;
      r.t[2] = r.h;
      r.ta[-2] = r.h;
      r.o = new;
      r.s = r.h;
      r.o.h = r.s;
      r.st.p = r.s;
      ok = r.randomize();
      `checkd(ok, 1);
      r.ta[-2] = new;
      ok = r.randomize();
      `checkd(ok, 0);
      r.ta[-2] = r.h;
      r.t[2] = null;
      ok = r.randomize();
      `checkd(ok, 0);
      ok = r.randomize() with {h == null;};
      `checkd(ok, 0);
      r.c_fixed.constraint_mode(0);
      ok = r.randomize();
      `checkd(ok, 1);
    end
    begin
      automatic Exprs e = new;
      automatic int ok;
      e.h = new;
      e.t[2] = e.h;
      ok = e.randomize();
      `checkd(ok, 1);
      `checkd(e.x < 9, 1);
      ok = e.randomize() with {x == (j > 0 ? 4'd5 : 4'd2);};
      `checkd(ok, 1);
      `checkd(e.x, 5);
      e.t[2] = new;
      ok = e.randomize();
      `checkd(ok, 0);
    end
    begin
      automatic Calls c = new;
      automatic int ok;
      automatic int seen_big = 0;
      c.h = new;
      c.s = c.h;
      c.t[1] = c.h;
      repeat (20) begin
        ok = c.randomize();
        `checkd(ok, 1);
        `checkd(c.x > 1 && c.x < 9 && c.x != 5 && c.x != 6, 1);
      end
      c.s = new;
      c.t[1] = null;
      repeat (40) begin
        ok = c.randomize();
        `checkd(ok, 1);
        if (c.x >= 9) seen_big = 1;
      end
      `checkd(seen_big, 1);
      c.t[0] = c.h;
      repeat (10) begin
        ok = c.randomize();
        `checkd(ok, 1);
        `checkd(c.x != 7, 1);
      end
    end
    begin
      // Classes whose randomize() never runs
      automatic Node n = new;
      automatic Frozen f = new;
      automatic Whole w = new;
      automatic Pair p = new;
      automatic Outer o = new;
      if ($test$plusargs("never")) begin
        f.h.rand_mode(0);
        w.rand_mode(0);
        void'(n.randomize());
        void'(f.randomize());
        void'(w.randomize());
        void'(p.randomize());
        void'(o.randomize());
      end
      `checkd(n.v, 0);
      `checkd(f.x, 0);
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

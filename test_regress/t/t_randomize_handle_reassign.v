// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// randomize() solves the members of the object a rand handle refers to at the
// time of the call, after the handle is reassigned between calls.

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0)
// verilog_format: on

class Sub;
  rand bit [6:0] x;
  rand bit [4:0] arr[3:1];
endclass

class SubDerived extends Sub;
  rand bit [2:0] w;
endclass

class Holder;
  rand Sub h;
  rand bit [5:0] y;
  constraint c {
    h.x == 7'(y) + 7'd3;
    h.arr[2] == 5'd7;
  }
endclass

typedef struct {
  rand bit [6:0] a;
  rand bit [2:0] b;
} pair_t;

class StructSub;
  rand pair_t p;
endclass

class StructHolder;
  rand StructSub h;
  constraint c {
    h.p.a == 7'd77;
    h.p.b == 3'd5;
  }
endclass

class LeafBase;
  bit [4:0] tag;
endclass

class Leaf extends LeafBase;
  rand bit [4:0] v;
endclass

class Mid;
  rand Leaf l;
  function new;
    l = new;
  endfunction
endclass

class Outer;
  rand Mid m;
  constraint c {m.l.v == 5'd21;}
endclass

class ShadowInner;
  rand bit [6:0] x;
endclass

typedef struct {rand bit [6:0] x;} shadow_t;

class ShadowBase;
  rand ShadowInner h;
  constraint c0 {h.x == 3;}
  function new;
    h = new;
  endfunction
  function bit ok0();
    return h.x == 3;
  endfunction
  function void poison();
    h.x = 0;
  endfunction
endclass

class ShadowDerived extends ShadowBase;
  rand shadow_t h;
  constraint c1 {h.x < 100;}
endclass

class EnumSub;
  typedef enum bit [1:0] {
    E0,
    E1,
    E2
  } e_t;
  rand e_t e;
endclass

typedef struct {rand EnumSub::e_t k;} enum_struct_t;

class EnumStructSub;
  rand enum_struct_t s;
  rand bit [3:0] x;
endclass

class EnumArraySub;
  rand EnumSub::e_t a[2];
  rand bit [3:0] x;
endclass

class EnumHolder;
  rand EnumSub h;
  rand EnumStructSub hs;
  rand EnumArraySub ha;
  constraint c {
    h.e != EnumSub::E0;
    hs.x == 4'd9;
    ha.x == 4'd9;
  }
endclass

class StaticHolder;
  static rand Leaf sl;
  constraint c {sl.v == 5'd9;}
endclass

class FrozenSub;
  rand bit [7:0] x;
endclass

class FrozenHolder;
  rand FrozenSub h;
  rand bit [7:0] y;
  constraint c {h.x == 8'd5;}
endclass

module t;
  initial begin
    Holder o;
    Sub s1, s2;
    SubDerived sd;
    int ok;
    o = new;
    s1 = new;
    s2 = new;
    sd = new;
    o.h = s1;
    ok = o.randomize();
    `checkd(ok, 1);
    `checkd(s1.x, 7'(o.y) + 7'd3);
    `checkd(s1.arr[2], 5'd7);
    s1.x = 0;
    s1.arr[2] = 0;
    o.h = s2;
    repeat (10) begin
      ok = o.randomize();
      `checkd(ok, 1);
      `checkd(s2.x, 7'(o.y) + 7'd3);
      `checkd(s2.arr[2], 5'd7);
    end
    `checkd(s1.x, 0);
    `checkd(s1.arr[2], 0);
    o.h = sd;
    ok = o.randomize();
    `checkd(ok, 1);
    `checkd(sd.x, 7'(o.y) + 7'd3);
    `checkd(sd.arr[2], 5'd7);
    o.h = s1;
    ok = o.randomize();
    `checkd(ok, 1);
    `checkd(s1.x, 7'(o.y) + 7'd3);
  end

  initial begin
    StructHolder o;
    StructSub s1, s2;
    int ok;
    o = new;
    s1 = new;
    s2 = new;
    o.h = s1;
    ok = o.randomize();
    `checkd(ok, 1);
    `checkd(s1.p.a, 7'd77);
    s1.p.a = 0;
    o.h = s2;
    ok = o.randomize();
    `checkd(ok, 1);
    `checkd(s2.p.a, 7'd77);
    `checkd(s2.p.b, 3'd5);
    `checkd(s1.p.a, 0);
  end

  initial begin
    Outer o;
    Mid m1, m2;
    Leaf l;
    int ok;
    o = new;
    m1 = new;
    m2 = new;
    l = new;
    o.m = m1;
    ok = o.randomize();
    `checkd(ok, 1);
    `checkd(m1.l.v, 5'd21);
    o.m = m2;
    ok = o.randomize();
    `checkd(ok, 1);
    `checkd(m2.l.v, 5'd21);
    m2.l = l;
    ok = o.randomize();
    `checkd(ok, 1);
    `checkd(l.v, 5'd21);
  end

  // A derived member hiding a base class handle with the same member names
  initial begin
    ShadowDerived src;
    ShadowDerived c;
    int ok;
    bit okb;
    src = new;
    ok = src.randomize();
    `checkd(ok, 1);
    c = new src;
    repeat (5) begin
      c.poison();
      ok = c.randomize() with {h.x < 50;};
      `checkd(ok, 1);
      okb = c.ok0();
      `checkd(okb, 1);
      `checkd(c.h.x < 50, 1);
    end
  end

  // Enum members of the objects reassigned handles refer to keep declared values
  initial begin
    EnumHolder o;
    EnumSub s1, s2;
    EnumStructSub t1, t2;
    EnumArraySub a1, a2;
    int ok;
    o = new;
    s1 = new;
    s2 = new;
    t1 = new;
    t2 = new;
    a1 = new;
    a2 = new;
    o.h = s1;
    o.hs = t1;
    o.ha = a1;
    ok = o.randomize();
    `checkd(ok, 1);
    o.h = s2;
    o.hs = t2;
    o.ha = a2;
    repeat (20) begin
      ok = o.randomize();
      `checkd(ok, 1);
      `checkd(s2.e inside {EnumSub::E0, EnumSub::E1, EnumSub::E2}, 1);
      `checkd(t2.s.k inside {EnumSub::E0, EnumSub::E1, EnumSub::E2}, 1);
      `checkd(a2.a[0] inside {EnumSub::E0, EnumSub::E1, EnumSub::E2}, 1);
      `checkd(a2.a[1] inside {EnumSub::E0, EnumSub::E1, EnumSub::E2}, 1);
    end
  end

  // randomize() succeeds after a static rand handle is reassigned
  initial begin
    StaticHolder o;
    Leaf l1, l2;
    int ok;
    o = new;
    l1 = new;
    l2 = new;
    StaticHolder::sl = l1;
    ok = o.randomize();
    `checkd(ok, 1);
    `checkd(l1.v, 5'd9);
    StaticHolder::sl = l2;
    ok = o.randomize();
    `checkd(ok, 1);
  end

  // randomize() succeeds after the base class handle a derived struct hides is reassigned
  initial begin
    ShadowDerived d;
    ShadowBase b;
    int ok;
    d = new;
    b = d;
    ok = d.randomize();
    `checkd(ok, 1);
    b.h = new;
    ok = d.randomize();
    `checkd(ok, 1);
  end

  // rand_mode(0) on a reassigned handle leaves the object it refers to unchanged
  initial begin
    FrozenHolder o;
    FrozenSub s1, s2;
    int ok;
    o = new;
    s1 = new;
    s2 = new;
    o.h = s1;
    ok = o.randomize();
    `checkd(ok, 1);
    o.h = s2;
    ok = o.randomize();
    `checkd(ok, 1);
    o.h.rand_mode(0);
    s2.x = 9;
    repeat (5) begin
      ok = o.randomize();
      `checkd(ok, 1);
      `checkd(s2.x, 9);
    end
  end

  initial begin
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

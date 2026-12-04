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

class Leaf;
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

class ArrHolder;
  rand Sub fa[3];
  rand Sub da[];
  rand Sub qa[$];
  rand Sub aa[int];
  rand bit [3:0] y;
  constraint c {
    foreach (fa[i]) fa[i].x == 7'(y) + 7'(i);
    foreach (da[i]) da[i].x == 7'd20 + 7'(i);
    foreach (qa[i]) qa[i].x == 7'd40 + 7'(i);
    foreach (aa[k]) aa[k].x == 7'(k);
  }
  function new;
    foreach (fa[i]) fa[i] = new;
  endfunction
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

  initial begin
    ArrHolder o;
    Sub n, old;
    SubDerived sd;
    int ok;
    o = new;
    ok = o.randomize();
    `checkd(ok, 1);
    old = o.fa[1];
    old.x = 0;
    n = new;
    o.fa[1] = n;
    sd = new;
    o.fa[2] = sd;
    o.da = new[2];
    foreach (o.da[i]) o.da[i] = new;
    n = new;
    o.qa.push_back(n);
    n = new;
    o.qa.push_back(n);
    n = new;
    o.aa[5] = n;
    repeat (3) begin
      ok = o.randomize();
      `checkd(ok, 1);
      foreach (o.fa[i]) `checkd(o.fa[i].x, 7'(o.y) + 7'(i));
      foreach (o.da[i]) `checkd(o.da[i].x, 7'd20 + 7'(i));
      foreach (o.qa[i]) `checkd(o.qa[i].x, 7'd40 + 7'(i));
      `checkd(o.aa[5].x, 7'd5);
    end
    `checkd(old.x, 0);
    old = o.qa.pop_back();
    old.x = 0;
    o.da = new[1](o.da);
    ok = o.randomize();
    `checkd(ok, 1);
    `checkd(o.qa[0].x, 7'd40);
    `checkd(o.da[0].x, 7'd20);
    `checkd(old.x, 0);
  end

  initial begin
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

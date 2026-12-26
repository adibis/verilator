// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class Inner;
  rand bit [3:0] v;
endclass

class Mid;
  rand Inner l;
endclass

typedef struct {
  rand Inner h;
  rand bit [3:0] x;
} hs_t;

typedef struct {rand Mid m;} ms_t;

class Holder;
  rand hs_t s;
  rand bit [3:0] y;
  constraint c {y == s.h.v;}
endclass

class Outer;
  rand Holder o;
  rand bit [3:0] y;
  constraint c {y == o.s.h.v;}
endclass

class Chain;
  rand ms_t s;
  rand bit [3:0] y;
  constraint c {y == s.m.l.v;}
endclass

module t;
  Holder h;
  Outer o;
  Chain c;

  initial begin
    h = new;
    void'(h.randomize());
    o = new;
    void'(o.randomize());
    c = new;
    void'(c.randomize());
  end
endmodule

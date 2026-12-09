// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

typedef struct {
  rand bit [6:0] f;
  rand bit [6:0] g;
} st_t;

typedef struct {
  rand st_t in;
  rand bit [6:0] z;
} nst_t;

class Sub;
  rand st_t s;
endclass

class Cls;
  rand st_t s;
  rand nst_t n;
  rand Sub h = new;
  constraint c {
    s.f < 100;
    n.in.f < 100;
    h.s.f < 100;
  }
endclass

module t;
  initial begin
    automatic Cls o = new;
    o.s.rand_mode(0);
    o.n.rand_mode(0);
    o.h.s.rand_mode(0);
    void'(o.randomize());
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class Item;
  rand bit [6:0] x;
endclass

typedef struct {rand bit [6:0] x;} pair_t;

class Cls;
  rand int idx;
  rand Item dh[];
  rand Item qh[$];
  rand pair_t sq[$];
  rand bit [6:0] probe;
  constraint c_dyn {probe == dh[idx].x;}
  constraint c_queue {probe == qh[idx].x;}
  constraint c_struct {probe == sq[idx].x;}
endclass

module t;
  initial begin
    automatic Cls c = new;
    void'(c.randomize());
  end
endmodule

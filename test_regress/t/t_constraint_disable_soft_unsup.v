// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class Cls;
  bit gate;
  rand bit [3:0] a[2];
  rand bit [3:0] p;
  constraint c_soft {soft p == 4'h5;}
  constraint c_rand_cond {foreach (a[i]) if (a[i] > 4'h7) disable soft p;}
  constraint c_if_foreach {if (gate) foreach (a[i]) disable soft p;}
endclass

module t;
  initial begin
    automatic Cls c = new;
    void'(c.randomize());
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class C;
  bit en = 1;
  rand bit [3:0] i, j;
  rand bit [3:0] arr[3];
  rand bit [3:0] q[$];
  rand int unsigned m[int];
  constraint c_if {
    if (en) {
      solve i before j;
      i < j;
    }
  }
  constraint c_else {
    if (!en) i == 0;
    else {
      solve j before i;
    }
  }
  constraint c_implication {
    en -> {
      solve i before j;
      i < j;
    }
  }
  constraint c_foreach {
    foreach (arr[k]) {
      if (en) {
        solve i before arr[k];
      }
    }
  }
  constraint c_foreach_in_if {
    if (en) {
      foreach (arr[k]) {
        solve i before arr[k];
      }
    }
  }
  constraint c_queue_size {
    if (en) {
      solve q.size before i;
    }
  }
  constraint c_assoc_and_var {
    if (en) {
      solve m.size, i before j;
    }
  }
endclass

module t;
  initial begin
    C o;
    int ok;
    o = new;
    ok = o.randomize();
    ok = o.randomize() with {
      if (o.en) {
        solve i before j;
      }
    };
  end
endmodule

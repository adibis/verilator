// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// An unpacked or dynamic variable is not the bit on_off argument of rand_mode() or
// constraint_mode() (IEEE 1800-2023 18.8, 18.9)

typedef struct {int a;} us_t;

class Cls;
  rand bit [7:0] x;
  constraint k {x < 10;}
  us_t us;
  bit da[];
  bit ua[2];
  bit q[$];
  int aa[int];

  task set_modes();
    rand_mode(us);
    rand_mode(da);
    constraint_mode(ua);
    constraint_mode(q);
    rand_mode(aa);
    this.rand_mode(us);
    this.constraint_mode(q);
  endtask
endclass

module t;
  initial begin
    automatic Cls c = new;
    c.set_modes();
  end
endmodule

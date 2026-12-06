// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

typedef struct {rand bit [6:0] f;} s_t;

class C;
  rand bit [6:0] arr[3];
  rand bit [6:0] v;
  rand s_t s;
  constraint c {
    soft arr[1] == 1;
    soft v == 2;
    soft s.f == 3;
    disable soft arr[1];
    disable soft v[2];
    disable soft s.f;
  }
endclass

module t;
  C c = new;
  initial void'(c.randomize());
endmodule

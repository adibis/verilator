// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

package Pkg;
  class Outer;
    rand int x;
    extern constraint c;
  endclass
  constraint Pkg::Outer::c { x == 1; }
endpackage

class Outer;
  class Inner;
    rand int y;
    extern constraint c;
  endclass
endclass

constraint $unit::Outer::Inner::c { y == 2; }

module t;
endmodule

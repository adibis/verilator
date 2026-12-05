// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class Other;
  class Inner;
    typedef bit [7:0] T;
  endclass
endclass

class Outer;
  class Inner;
    typedef int T;
    extern function Other::Inner::T f();
  endclass
endclass

function Other::Inner::T Outer::Inner::f();  // <--- Unsupported
  return 1;
endfunction

module t;
endmodule

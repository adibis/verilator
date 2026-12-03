// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class Base;
endclass

class Derived extends Base;
  rand int x;
  int y;
  function int g();
    return 1;
  endfunction
  // 'super.' names only base class members, as outside 'with'
  function void go();
    void'(randomize() with { x == super.y; });
    void'(randomize() with { x == super.g(); });
  endfunction
endclass

module t;
  initial begin
    automatic Derived d = new;
    d.go();
  end
endmodule

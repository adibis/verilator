// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class Cls;
  rand int x;
  int y;
  function int get();
    return x;
  endfunction
endclass

module t;
  initial begin
    automatic Cls c = new;
    automatic int q[$] = '{1, 2, 3};
    automatic int found[$];
    // An inline constraint reads the item of an enclosing array method
    found = q.find(e) with (c.randomize() with {x == e;} != 0);
    found = q.find(e) with (c.randomize(y) with {y == e;} != 0);
    // A call in the same statement as randomize() with arguments in a with clause
    found = q.find(e) with (c.randomize(y) != 0 && c.get() > e);
  end
endmodule

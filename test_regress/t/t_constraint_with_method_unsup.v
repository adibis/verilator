// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class C;
  rand int x;
  int na[3];
  constraint c {na.sum() with (x + $sformatf("%0d", 1).len()) == 6;}
endclass

module t;
  initial begin
    automatic C c = new;
    void'(c.randomize() with {na.sum() with ($sformatf("%0d", x).len()) == 6;});
    $finish;
  end
endmodule

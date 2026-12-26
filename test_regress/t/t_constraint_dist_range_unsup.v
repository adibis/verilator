// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class C;
  rand bit [64:0] x;
  rand bit [64:0] y;
  constraint cx {
    x dist {
      [65'd0 : 65'h1_0000_0000_0000_0000] :/ 1
    };
  }
  constraint cy {
    y dist {
      [65'h1_0000_0000_0000_0000 : 65'h1_ffff_ffff_ffff_ffff] := 1,
      65'd0 := 1
    };
  }
endclass

module t;
  initial begin
    automatic C c = new;
    void'(c.randomize());
    $finish;
  end
endmodule

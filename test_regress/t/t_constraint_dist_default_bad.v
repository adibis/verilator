// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class C;
  rand bit [7:0] x;
  constraint c {
    // BAD: more than one default item (IEEE 1800-2023 18.5.3)
    x dist {
      default :/ 1,
      8'd1 := 1,
      default :/ 2
    };
  }
endclass

module t;
  initial begin
    C c;
    c = new;
    void'(c.randomize());
    $finish;
  end
endmodule

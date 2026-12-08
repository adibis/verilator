// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class StaticOnly;
  rand bit [3:0] value;
  static constraint static_con {value != 4'd0;}
endclass

module t;
  StaticOnly obj;
  initial begin
    obj.constraint_mode(0);  // BAD IEEE 8.4
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

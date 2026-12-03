// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class Packet;
  rand bit [6:0] arr[101];
  constraint c_unique {unique {arr};}
endclass

module t;
  initial begin
    automatic Packet p = new;
    automatic int randomize_result;
    randomize_result = p.randomize();
    $finish;
  end
endmodule

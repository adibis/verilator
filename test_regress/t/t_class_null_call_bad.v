// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

class Cls;
  int imembera;
  task set(int value);
    imembera = value;
  endtask
endclass

module t;
  Cls c;
  initial begin
    c = null;
    c.set(10);  // BAD IEEE 8.4
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

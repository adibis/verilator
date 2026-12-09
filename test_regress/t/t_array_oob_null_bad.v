// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class Cls;
  int k;
endclass

module t;
  Cls ch[3];
  int a[-1:1];
  int i;
  initial begin
    foreach (ch[j]) ch[j] = new;
    i = int'($time) + 4;
    ch[i].k = 9;  // BAD: out of range reads null (IEEE 1800-2023 7.4.6, 8.4)
    foreach (a[j]) i += ch[j].k;
    i = 9;
    i += ch[i].k;
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

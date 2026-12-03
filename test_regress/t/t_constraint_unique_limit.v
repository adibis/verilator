// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class Packet;
  rand bit [10:0] arr[400:1];

  constraint c_unique {unique {arr};}
endclass

module t;
  initial begin
    automatic Packet p1 = new;
    automatic Packet p2 = new;
    automatic int seen[bit [10:0]];
    automatic int randomize_result;
    randomize_result = p1.randomize();
    `checkd(randomize_result, 1);
    randomize_result = p2.randomize();
    `checkd(randomize_result, 1);
    foreach (p1.arr[i]) seen[p1.arr[i]] = 1;
    `checkd(seen.num(), 400);
    seen.delete();
    foreach (p2.arr[i]) seen[p2.arr[i]] = 1;
    `checkd(seen.num(), 400);
    if (p1.arr == p2.arr) `stop;
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

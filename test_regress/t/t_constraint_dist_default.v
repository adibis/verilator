// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// A 'default :/' item weights each value no other item lists equally (IEEE 1800-2023 18.5.3)

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define check_range(gotv,minv,maxv) do if ((gotv) < (minv) || (gotv) > (maxv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d-%0d\n", `__FILE__,`__LINE__, (gotv), (minv), (maxv)); `stop; end while(0);
// verilog_format: on

class Dists;
  rand bit [3:0] x;
  rand bit y;
  rand bit [63:0] q;
  // verilator lint_off WIDTH
  constraint c_x {x dist {7 := 1, 7 := 0, 16 := 0, default :/ 3};}
  // verilator lint_on WIDTH
  constraint c_y {y dist {0 := 1, 1 := 3, default :/ 6};}
  constraint c_q {q dist {default :/ 1};}
endclass

module t;
  initial begin
    automatic Dists obj = new, obj2 = new;
    int ok, cx[16], cy[2], cq;
    bit [3:0] seq1[$], seq2[$];
    repeat (2000) begin
      ok = obj.randomize();
      `checkd(ok, 1);
      ++cx[obj.x];
      ++cy[obj.y];
      cq += obj.q[63];
    end
    // Seven takes a quarter; the 15 other values share the rest equally
    `check_range(cx[7], 400, 600);
    for (int v = 0; v < 16; ++v) if (v != 7) `check_range(cx[v], 50, 150);
    // Every value is listed, so the default weight counts for nothing
    `check_range(cy[0], 400, 600);
    `check_range(cq, 880, 1120);

    // Objects with the same seed draw the same values
    obj.srandom(11);
    obj2.srandom(11);
    repeat (40) begin
      ok = obj.randomize();
      `checkd(ok, 1);
      ok = obj2.randomize();
      `checkd(ok, 1);
      seq1.push_back(obj.x);
      seq2.push_back(obj2.x);
    end
    `checkd(seq1 == seq2, 1);

    // A frozen value outside the listed items satisfies the dist
    obj.x = 9;
    obj.x.rand_mode(0);
    ok = obj.randomize();
    `checkd(ok, 1);
    `checkd(obj.x, 9);

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

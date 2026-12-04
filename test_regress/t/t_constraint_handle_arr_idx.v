// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class Item;
  rand bit [6:0] x;
  rand bit [64:0] wide;
endclass

class Cls;
  rand int idx;
  rand bit [2:0] sel;
  rand bit en;
  rand Item h[3:1];
  rand Item g[2:6];
  rand bit [6:0] probe;
  rand bit [6:0] q;
  rand bit [64:0] w;
  constraint c_range {
    idx inside {[1 : 3]};
    sel inside {[2 : 6]};
  }
  constraint c_elem {
    probe == h[idx].x;
    w == h[idx].wide;
  }
  constraint c_target {
    g[sel].x == 7'd77;
    en -> q == g[sel].x + h[idx].x;
  }
  function new();
    foreach (h[i]) h[i] = new;
    foreach (g[i]) g[i] = new;
  endfunction
endclass

class Big;
  rand int idx;
  rand Item h[17];
  rand bit [6:0] probe;
  constraint c_big {probe == h[idx].x;}
  function new();
    foreach (h[i]) h[i] = new;
  endfunction
endclass

module t;
  initial begin
    automatic Cls c = new;
    automatic int seenIdx[int];
    automatic int seenSel[int];
    automatic int seenEn = 0;
    automatic int randomize_result;
    repeat (40) begin
      randomize_result = c.randomize();
      `checkd(randomize_result, 1);
      `checkd(c.probe, c.h[c.idx].x);
      `checkd(c.w, c.h[c.idx].wide);
      `checkd(c.g[c.sel].x, 77);
      if (c.en) begin
        `checkd(c.q, 7'd77 + c.probe);
        ++seenEn;
      end
      seenIdx[c.idx] = 1;
      seenSel[int'(c.sel)] = 1;
    end
    `checkd(seenIdx.num(), 3);
    if (seenSel.num() < 3) `stop;
    if (seenEn == 0) `stop;

    c.c_elem.constraint_mode(0);
    randomize_result = c.randomize();
    `checkd(randomize_result, 1);
    c.c_elem.constraint_mode(1);

    repeat (10) begin
      randomize_result = c.randomize() with {probe == h[idx].x + 1;};
      `checkd(randomize_result, 0);
      randomize_result = c.randomize() with {
        idx == 2;
        h[idx].x == 7'd5;
      };
      `checkd(randomize_result, 1);
      `checkd(c.h[2].x, 5);
      `checkd(c.probe, 5);
    end

    begin
      automatic Big b = new;
      b.c_big.constraint_mode(0);
      randomize_result = b.randomize();
      `checkd(randomize_result, 1);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

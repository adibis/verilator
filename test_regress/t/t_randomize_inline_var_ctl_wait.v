// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class Pair;
  rand int x;
  rand int y;
endclass

class Modes;
  rand int x;
  rand int y;
  constraint c {x inside {[1 : 3]};}
  function int um();
    return x.rand_mode() + 2 * y.rand_mode();
  endfunction
endclass

module t;
  bit go;
  initial begin
    automatic Pair p = new;
    automatic int y_mode = -1;
    automatic int n = 0;
    fork
      wait (go && p.randomize(x) != 0);
      begin
        // While the wait blocks, other code sees the modes of the user
        #1 y_mode = p.y.rand_mode();
        go = 1;
      end
    join
    `checkd(y_mode, 1);
    `checkd(p.x.rand_mode(), 1);
    `checkd(p.y.rand_mode(), 1);
    // So it does during an intra-assignment delay
    y_mode = -1;
    fork
      n = #2 p.randomize(x);
      #1 y_mode = p.y.rand_mode();
    join
    `checkd(n, 1);
    `checkd(y_mode, 1);
    $write("*-* All Finished *-*\n");
    $finish;
  end

  // An assertion's action blocks and the body of a statement with a sampled value function see
  // the modes of the user after the call returns
  Modes am = new;
  logic clk = 0;
  logic trig = 0;
  int pass_n = -1, fail_n = -1, rose_n = -1;
  always #1 clk = !clk;
  assert property (@(posedge clk) trig) pass_n = am.randomize(x) * 10 + am.um();
  assert property (@(posedge clk) !trig)
  else fail_n = am.randomize(x) * 10 + am.um();
  always @(posedge clk) if ($rose(trig)) rose_n = am.randomize(x) * 10 + am.um();
  initial begin
    am.y = 15;
    trig = 1;
    #2;
    `checkd(pass_n, 13);
    `checkd(fail_n, 13);
    `checkd(rose_n, 13);
    `checkd(am.y, 15);
  end

  // Not changed: a unique if condition keeps the save and restore around the whole statement,
  // so the branch it selects still sees the call's modes
  initial begin
    automatic Modes um = new;
    automatic int sel = 3;
    automatic int ok = 0;
    um.y = 15;
    unique if (sel == 7) ok = 2;
    else if (um.randomize(x) != 0) ok = 1;
    `checkd(ok, 1);
    `checkd(um.um(), 3);
    `checkd(um.y, 15);
  end
endmodule

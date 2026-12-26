// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// randomize() with arguments as a $monitor or $strobe argument randomizes only its arguments,
// each time the argument is evaluated (IEEE 1800-2023 18.11, 21.2.2, 21.2.3)

class Sub;
  rand bit [3:0] z;
  rand bit [3:0] w;
endclass

class Pair;
  rand bit [3:0] x;
  rand bit [3:0] y;
  rand Sub sub;
  function new;
    sub = new;
  endfunction
endclass

module t;
  int tick = 0;

  // Traced by $monitor, so static (IEEE 1800-2023 13.3.2)
  Pair p = new;

  task monitor_task;
    Pair tp;
    tp = new;
    tp.y = 4;
    $monitor("MON_TASK tick=%0d r=%0d", tick, tp.randomize(x));
    #1 tick = 3;
    #1 $monitoroff;
    `checkd(tp.y, 4);
  endtask

  initial begin
    automatic Pair q = new;
    // $monitor: each change redraws x only
    p.y = 9;
    $monitor("MON tick=%0d r=%0d", tick, p.randomize(x));
    #1 tick = 1;
    #1 tick = 2;
    #1 $monitoroff;
    `checkd(p.y, 9);
    `checkd(p.x.rand_mode(), 1);
    `checkd(p.y.rand_mode(), 1);
    // $monitor in a task, on its own object
    $monitoron;
    monitor_task;
    // $strobe: two calls in one statement, one through a member object
    q.y = 7;
    $strobe("STR r=%0d s=%0d", q.randomize(x), q.randomize(sub.z));
    #1;
    `checkd(q.y, 7);
    // Not changed: with a 'with' clause the save and restore stay around the statement, so the
    // later evaluation solves y too
    q.y = 7;
    $strobe("STR_WITH r=%0d", q.randomize(x) with {x > 2;});
    #1;
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

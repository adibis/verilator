// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// In a class, rand_mode() and constraint_mode() are its built-in methods even when an enclosing
// scope declares something of that name (IEEE 1800-2023 18.8, 18.9)
module t;
  int rand_mode = 5;
  int calls = 0;
  task constraint_mode(int a);
    calls += a;
  endtask

  class Cls;
    rand int x;
    constraint c {x == 5;}
    function void off();
      constraint_mode(0);
      rand_mode(0);
    endfunction
    task on();
      constraint_mode(1);
      rand_mode(1);
    endtask
  endclass

  initial begin
    automatic Cls obj = new;
    obj.off();
    `checkd(obj.c.constraint_mode(), 0);
    `checkd(obj.x.rand_mode(), 0);
    obj.on();
    `checkd(obj.c.constraint_mode(), 1);
    `checkd(obj.x.rand_mode(), 1);
    `checkd(calls, 0);
    `checkd(rand_mode, 5);
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

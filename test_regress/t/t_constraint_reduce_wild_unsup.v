// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class WcSum;
  rand int items[*];
  bit en = 0;
  constraint c_count {if (en) items.sum() with (item == 5 ? 1 : 0) == 2;}
  constraint c_total {items.sum() == 10;}
  constraint c_index {items.sum() with (item.index == "a" ? item : 0) == 5;}
endclass

module t;
  initial begin
    WcSum w;
    int ok;
    w = new;
    w.items[0] = 0;
    w.items[1] = 0;
    w.items[2] = 0;
    // Disabled constraints are not solved
    w.c_count.constraint_mode(0);
    w.c_total.constraint_mode(0);
    w.c_index.constraint_mode(0);
    ok = w.randomize();
    `checkd(ok, 1);
    // Reported even under a false guard, as the constraint is built before it is solved
    w.c_count.constraint_mode(1);
    ok = w.randomize();
    `stop;
  end
endmodule

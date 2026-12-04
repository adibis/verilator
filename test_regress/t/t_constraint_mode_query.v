// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// The constraint_mode() and rand_mode() queries return a signed int
// (IEEE 1800-2023 18.8, 18.9).

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0)
// verilog_format: on

class C;
  rand bit [6:0] x;
  static rand bit [4:0] sx;
  constraint s {x < 9;}
  static constraint ss {sx < 9;}
  function int self_query();
    return (s.constraint_mode() - 2) + (x.rand_mode() - 2);
  endfunction
endclass

module t;
  initial begin
    automatic C c = new;
    automatic C ca[2];
    automatic C h;
    automatic bit b;
    automatic int v;
    ca[0] = new;
    ca[1] = new;
    h = ca[1];
    b = (c.s.constraint_mode() - 2) < 0;
    `checkd(b, 1'b1);
    b = c.s.constraint_mode() > -1;
    `checkd(b, 1'b1);
    v = c.s.constraint_mode() - 2;
    `checkd(v, -1);
    v = -c.ss.constraint_mode();
    `checkd(v, -1);
    v = (h.s.constraint_mode() - 3) / 2;
    `checkd(v, -1);
    v = (c.ss.constraint_mode() - 2) >>> 1;
    `checkd(v, -1);
    v = $bits(c.s.constraint_mode());
    `checkd(v, 32);
    v = c.s.constraint_mode() ? 4 : 5;
    `checkd(v, 4);
    v = c.self_query();
    `checkd(v, -2);
    b = (c.x.rand_mode() - 2) < 0;
    `checkd(b, 1'b1);
    b = (c.sx.rand_mode() - 2) < 0;
    `checkd(b, 1'b1);
    b = (h.x.rand_mode() - 2) < 0;
    `checkd(b, 1'b1);
    v = ca[0].x.rand_mode() - 2;
    `checkd(v, -1);
    c.s.constraint_mode(0);
    c.ss.constraint_mode(0);
    v = c.s.constraint_mode() - 1;
    `checkd(v, -1);
    b = (h.ss.constraint_mode() - 1) < 0;
    `checkd(b, 1'b1);
    if (!c.s.constraint_mode()) v = 6;
    `checkd(v, 6);
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

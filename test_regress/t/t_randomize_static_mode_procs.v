// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// Any process may set the mode of a static random variable or a static constraint

class ModeComb;
  static rand bit [3:0] s;
endclass

class ModeFunc;
  static rand bit [3:0] s;
endclass

class ModeArgs;
  static rand bit [3:0] s;
  constraint c_s {s > 2;}
endclass

class ModeObj;
  static rand bit [3:0] s;
  rand bit [3:0] d;
endclass

class ModePlain;
  static rand bit [3:0] s;
endclass

class ModeCons;
  rand bit [3:0] v;
  static constraint c_v {v inside {[10 : 12]};}
endclass

module t;
  logic en = 0;
  logic clk = 0;

  // Test: rand_mode() from always_comb and from initial
  ModeComb mcomb = new;
  always_comb if (en) mcomb.s.rand_mode(0);
  initial begin
    mcomb.s.rand_mode(1);
    `checkd(mcomb.s.rand_mode(), 1);
    #2;
    `checkd(mcomb.s.rand_mode(), 0);
  end

  // Test: rand_mode() through a function from always_comb, and directly from initial
  ModeFunc mfunc = new;
  function automatic void set_func_mode(bit on);
    mfunc.s.rand_mode(on);
  endfunction
  always_comb if (en) set_func_mode(0);
  initial begin
    mfunc.s.rand_mode(1);
    `checkd(mfunc.s.rand_mode(), 1);
    #2;
    `checkd(mfunc.s.rand_mode(), 0);
  end

  // Test: randomize() with a static argument from always_ff and from initial
  ModeArgs margs = new;
  int ff_ok = -1;
  always_ff @(posedge clk) ff_ok <= margs.randomize(s);
  initial begin
    int ok;
    ok = margs.randomize(s);
    `checkd(ok, 1);
    `checkd(ModeArgs::s > 2, 1);
    #2;
    `checkd(ff_ok, 1);
    `checkd(ModeArgs::s > 2, 1);
    `checkd(margs.s.rand_mode(), 1);
  end

  // Test: object rand_mode() from always_comb and from initial
  ModeObj mobj = new;
  always_comb if (en) mobj.rand_mode(0);
  initial begin
    mobj.rand_mode(1);
    `checkd(mobj.s.rand_mode(), 1);
    `checkd(mobj.d.rand_mode(), 1);
    #2;
    `checkd(mobj.s.rand_mode(), 0);
    `checkd(mobj.d.rand_mode(), 0);
  end

  // Test: rand_mode() from two always blocks
  ModePlain mplain = new;
  always @(posedge clk) mplain.s.rand_mode(0);
  always @(negedge clk) mplain.s.rand_mode(1);
  initial begin
    #2;
    `checkd(mplain.s.rand_mode(), 0);
    #2;
    `checkd(mplain.s.rand_mode(), 1);
  end

  // Test: constraint_mode() of a static constraint from always_comb and from initial
  ModeCons mcons = new;
  always_comb if (en) mcons.c_v.constraint_mode(0);
  initial begin
    mcons.c_v.constraint_mode(1);
    `checkd(mcons.c_v.constraint_mode(), 1);
    #2;
    `checkd(mcons.c_v.constraint_mode(), 0);
  end

  initial begin
    #1;
    en = 1;
    clk = 1;
    #2;
    clk = 0;
    #2;
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

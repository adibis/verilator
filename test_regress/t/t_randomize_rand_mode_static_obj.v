// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// Object-level rand_mode() of a sub-object and through a base class handle, and constraint_mode()
// of a sub-object's constraint, next to a read of a static rand array whose rand_mode is off
class ObjChild;
  rand bit [6:0] v;
  constraint c {v < 7'd100;}
endclass

class ObjDerived extends ObjChild;
  rand bit [6:0] dv;
  constraint cd {dv != 7'd0;}
endclass

class ObjHolder;
  static rand bit [6:0] ma[2];
  rand bit [6:0] py;
  rand ObjChild frozen = new;
  rand ObjChild free = new;
  rand ObjDerived derived = new;
  constraint c {py == ma[1];}
endclass

module t;
  initial begin
    automatic ObjHolder o = new;
    automatic ObjChild bh = o.derived;
    automatic int nok = 0;
    automatic bit big = 0;
    ObjHolder::ma = '{7'd1, 7'd2};
    ObjHolder::ma.rand_mode(0);
    o.frozen.v = 7'd33;
    o.frozen.rand_mode(0);
    o.free.c.constraint_mode(0);
    o.derived.dv = 7'd44;
    bh.rand_mode(0);
    repeat (30) begin
      if (o.randomize() == 1) begin
        ++nok;
        `checkd(o.py, 2);
        if (o.free.v >= 7'd100) big = 1;
      end
      `checkd(o.frozen.v, 33);
      `checkd(o.derived.dv, 44);
    end
    if (nok > 0) `checkd(big, 1);
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

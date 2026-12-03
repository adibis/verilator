// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

interface class Getter;
  pure virtual function int get();
endclass

interface class Putter;
  pure virtual function void put(int v);
endclass

interface class GetPutter extends Getter, Putter;
endclass

interface class ParamGetter #(type T = int);
  pure virtual function T pget();
endclass

class Impl implements Getter;
  rand bit [6:0] x;
  constraint c_x { x < 7'd10; }
  virtual function int get();
    return int'(x);
  endfunction
endclass

class ImplBoth implements Getter, Putter;
  rand bit [8:0] y;
  static rand bit [4:0] s;
  constraint c_y { y > 9'd300; y < 9'd310; }
  virtual function int get();
    return int'(y);
  endfunction
  virtual function void put(int v);
    y = 9'(v);
  endfunction
endclass

class ImplExt extends Impl implements GetPutter, ParamGetter#(bit [2:0]);
  rand bit [6:0] z;
  constraint c_z { z == x + 7'd1; }
  virtual function void put(int v);
    z = 7'(v);
  endfunction
  virtual function bit [2:0] pget();
    return 3'(z);
  endfunction
endclass

module t;
  initial begin
    Impl a;
    ImplBoth b;
    ImplExt e;
    Getter g;
    int ok;
    int seen_nonzero;
    a = new;
    b = new;
    e = new;
    seen_nonzero = 0;
    repeat (20) begin
      ok = a.randomize();
      `checkd(ok, 1);
      `checkd(a.x < 10, 1'b1);
      if (a.x != 0) seen_nonzero = 1;
      ok = b.randomize();
      `checkd(ok, 1);
      `checkd(b.y > 300 && b.y < 310, 1'b1);
      ok = e.randomize();
      `checkd(ok, 1);
      `checkd(e.x < 10, 1'b1);
      `checkd(e.z, e.x + 1);
    end
    `checkd(seen_nonzero, 1);

    a.x.rand_mode(0);
    a.x = 7'd4;
    ok = a.randomize();
    `checkd(ok, 1);
    `checkd(a.x, 4);

    b.c_y.constraint_mode(0);
    b.y.rand_mode(0);
    b.y = 9'd17;
    ok = b.randomize();
    `checkd(ok, 1);
    `checkd(b.y, 17);

    e.c_x.constraint_mode(0);
    e.x.rand_mode(0);
    e.x = 7'd50;
    ok = e.randomize();
    `checkd(ok, 1);
    `checkd(e.z, 51);
    g = e;
    `checkd(g.get(), 50);
    `checkd(e.pget(), 3'(51));

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

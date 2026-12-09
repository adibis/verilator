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
  bit [6:0] k = 7'd3;
  constraint c_x { x < 7'd10; }
  virtual function int get();
    return int'(x);
  endfunction
endclass

class ImplBoth implements Getter, Putter;
  rand bit [8:0] y;
  constraint c_y { y > 9'd300; y < 9'd310; }
  virtual function int get();
    return int'(y);
  endfunction
  virtual function void put(int v);
    y = 9'(v);
  endfunction
endclass

class ImplMulti implements GetPutter, ParamGetter#(bit [2:0]);
  rand bit [6:0] x;
  rand bit [6:0] z;
  constraint c_x { x < 7'd10; }
  constraint c_z { z == x + 7'd1; }
  virtual function int get();
    return int'(x);
  endfunction
  virtual function void put(int v);
    z = 7'(v);
  endfunction
  virtual function bit [2:0] pget();
    return 3'(z);
  endfunction
endclass

interface class Tagged;
  pure virtual function int tag();
endclass

interface class TaggedA extends Tagged;
endclass

interface class TaggedB extends Tagged;
endclass

interface class TaggedMore extends TaggedA, TaggedB;
endclass

interface class Lonely;
endclass

// An object without constraints is randomized through a rand interface class handle
class TagImpl implements TaggedMore;
  rand bit [6:0] t;
  virtual function int tag();
    return int'(t);
  endfunction
endclass

class TagBase implements Tagged;
  rand bit [3:0] n;
  virtual function int tag();
    return int'(n);
  endfunction
endclass

class TagSub extends TagBase implements TaggedA;
endclass

typedef struct {
  rand Tagged h;
  Tagged other;
} tagged_s;

class TagHolder;
  rand Tagged h;
  rand Lonely l;
  rand tagged_s s;
endclass

class StaticBase;
  rand bit [3:0] a;
  static constraint c_lo { a < 4'd5; }
endclass

class StaticDerived extends StaticBase;
  static rand bit [3:0] s;
  rand bit [3:0] b;
  static constraint c_hi { a > 4'd1; }
  constraint c_b { b == a; }
endclass

// An extended implementing class, and one with a static rand variable, compile while unrandomized
class PlainBase implements Getter;
  rand bit [3:0] v;
  virtual function int get();
    return int'(v);
  endfunction
endclass

class PlainDerived extends PlainBase;
endclass

class PlainStatic implements Getter;
  static rand bit [3:0] s;
  virtual function int get();
    return int'(s);
  endfunction
endclass

module t;
  initial begin
    Impl a;
    ImplBoth b;
    ImplMulti e;
    PlainDerived pd;
    PlainStatic ps;
    StaticDerived sd;
    TagImpl ti;
    TagHolder th;
    Getter g;
    int ok;
    int seen_nonzero;
    a = new;
    b = new;
    e = new;
    pd = new;
    ps = new;
    `checkd(pd.get() + ps.get(), 0);
    ti = new;
    th = new;
    th.h = ti;
    th.s.h = ti;
    seen_nonzero = 0;
    repeat (10) begin
      ok = th.randomize();
      `checkd(ok, 1);
      `checkd(th.h.tag(), int'(ti.t));
      if (ti.t != 0) seen_nonzero = 1;
    end
    `checkd(seen_nonzero, 1);
    sd = new;
    repeat (10) begin
      ok = sd.randomize();
      `checkd(ok, 1);
      `checkd(sd.a > 1 && sd.a < 5, 1'b1);
      `checkd(sd.b, sd.a);
    end
    sd.c_hi.constraint_mode(0);
    sd.c_b.constraint_mode(0);
    sd.a.rand_mode(0);
    sd.s.rand_mode(0);
    sd.a = 4'd1;
    sd.s = 4'd7;
    ok = sd.randomize();
    `checkd(ok, 1);
    `checkd(sd.a, 1);
    `checkd(sd.s, 7);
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

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class C;
  rand bit [4:0] x;
  rand bit [4:0] y;
  static constraint s {x == 5'd19;}
  constraint n {y == 5'd3;}
  static function int get();
    return s.constraint_mode();
  endfunction
  static function void set(bit on);
    s.constraint_mode(on);
  endfunction
endclass

class Ctor;
  rand bit [2:0] w;
  static constraint s {w == 3'd5;}
  function new(bit on);
    s.constraint_mode(on);
  endfunction
endclass

class Base;
  rand bit [6:0] a;
  static constraint sa {a == 7'd77;}
endclass

class Derived extends Base;
  rand bit [6:0] b;
  static constraint sb {b == 7'd66;}
  static function int getA();
    return sa.constraint_mode();
  endfunction
  static function int getB();
    return sb.constraint_mode();
  endfunction
endclass

class Sibling extends Base;
  rand bit [6:0] c;
  static constraint sc {c == 7'd55;}
  static function void setC(bit on);
    sc.constraint_mode(on);
  endfunction
endclass

class Q #(int W = 4);
  rand bit [W-1:0] x;
  static constraint s {x == 3;}
  static function int get();
    return s.constraint_mode();
  endfunction
  static function void set(bit on);
    s.constraint_mode(on);
  endfunction
endclass

class OwnInit;
  rand bit [2:0] v;
  static constraint s {v == 3'd6;}
  static function int off();
    s.constraint_mode(0);
    return 1;
  endfunction
  static int done = off();
  static function int get();
    return s.constraint_mode();
  endfunction
endclass

class ModInit;
  rand bit [2:0] v;
  static constraint s {v == 3'd2;}
  static function int off();
    s.constraint_mode(0);
    return 1;
  endfunction
  static function int get();
    return s.constraint_mode();
  endfunction
endclass

class Expr;
  rand bit [3:0] x;
  rand int y;
  static constraint s {x == 4'd9;}
  constraint q {y == s.constraint_mode() + 5;}
endclass

package P;
  int pkgOff = ModInit::off();
endpackage

module t;
  initial begin
    C c;
    int ok;
    int differ;
    `checkd(C::get(), 1);
    C::set(0);
    `checkd(C::get(), 0);
    c = new;
    `checkd(c.s.constraint_mode(), 0);
    differ = 0;
    repeat (40) begin
      ok = c.randomize();
      `checkd(ok, 1);
      `checkd(c.y, 3);
      if (c.x != 19) ++differ;
    end
    if (differ == 0) `stop;
    c.s.constraint_mode(1);
    repeat (10) begin
      ok = c.randomize();
      `checkd(ok, 1);
      `checkd(c.x, 19);
    end
  end

  Ctor staticCtor = new(0);
  initial begin
    Ctor c;
    `checkd(staticCtor.s.constraint_mode(), 0);
    c = new(0);
    `checkd(c.s.constraint_mode(), 0);
    c = new(1);
    `checkd(c.s.constraint_mode(), 1);
  end

  initial begin
    Derived d;
    Sibling sib;
    int ok;
    `checkd(Derived::getA(), 1);
    `checkd(Derived::getB(), 1);
    Sibling::setC(0);
    `checkd(Derived::getB(), 1);
    d = new;
    d.sa.constraint_mode(0);
    `checkd(d.sa.constraint_mode(), 0);
    `checkd(d.sb.constraint_mode(), 1);
    d.sa.constraint_mode(1);
    d.sb.constraint_mode(0);
    `checkd(Derived::getA(), 1);
    `checkd(Derived::getB(), 0);
    sib = new;
    `checkd(sib.sc.constraint_mode(), 0);
    `checkd(sib.sa.constraint_mode(), 1);
    sib.sc.constraint_mode(1);
    `checkd(Derived::getB(), 0);
    d.sb.constraint_mode(1);
    ok = d.randomize();
    `checkd(ok, 1);
    `checkd(d.a, 77);
    `checkd(d.b, 66);
    ok = sib.randomize();
    `checkd(ok, 1);
    `checkd(sib.c, 55);
  end

  int modOff = OwnInit::off();
  initial begin
    `checkd(modOff, 1);
    `checkd(P::pkgOff, 1);
    `checkd(OwnInit::get(), 0);
    `checkd(ModInit::get(), 0);
  end

  Expr exprObj = new;
  int assigned;
  int clocked;
  bit clk;
  assign assigned = exprObj.s.constraint_mode() + 10;
  always #1 clk = ~clk;
  always @(posedge clk iff exprObj.s.constraint_mode() == 0) ++clocked;
  initial begin
    int ok;
    #2;
    `checkd(assigned, 11);
    `checkd(clocked, 0);
    ok = exprObj.randomize();
    `checkd(ok, 1);
    `checkd(exprObj.y, 6);
    exprObj.s.constraint_mode(0);
    #4;
    `checkd(assigned, 10);
    if (clocked == 0) `stop;
    ok = exprObj.randomize();
    `checkd(ok, 1);
    `checkd(exprObj.y, 5);
  end

  initial begin
    `checkd(Q#(4)::get(), 1);
    `checkd(Q#(6)::get(), 1);
    Q#(4)::set(0);
    `checkd(Q#(4)::get(), 0);
    `checkd(Q#(6)::get(), 1);
    #10;
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

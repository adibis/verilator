// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

package P;
  class PC;
    rand bit [6:0] x;
    static constraint s {x == 7'd77;}
  endclass
endpackage

class C;
  rand bit [4:0] x;
  rand bit [4:0] y;
  static constraint s {x == 5'd19;}
  constraint n {y == 5'd3;}
  function void setFromMethod(bit on);
    C::s.constraint_mode(on);
  endfunction
  static function int getFromStatic();
    return C::s.constraint_mode();
  endfunction
endclass

class D extends C;
endclass

class E;
  rand bit [2:0] w;
  static constraint s {w == 3'd5;}
  function void setOther(bit on);
    C::s.constraint_mode(on);
  endfunction
  function int getOther();
    return C::s.constraint_mode();
  endfunction
endclass

class N;
  rand bit [5:0] v;
  static constraint s {v == 6'd45;}
endclass

class Q #(int W = 4);
  rand bit [W-1:0] x;
  static constraint s {x == 3;}
endclass

module t;
  initial begin
    automatic C c1 = new;
    automatic C c2 = new;
    C::s.constraint_mode(0);
    `checkd(C::s.constraint_mode(), 0);
    `checkd(c1.s.constraint_mode(), 0);
    `checkd(c2.s.constraint_mode(), 0);
    c2.s.constraint_mode(1);
    `checkd(C::s.constraint_mode(), 1);
    `checkd(c1.n.constraint_mode(), 1);
  end

  initial begin
    N nobj;
    int ok;
    `checkd(N::s.constraint_mode(), 1);
    N::s.constraint_mode(0);
    `checkd(N::s.constraint_mode(), 0);
    nobj = new;
    `checkd(nobj.s.constraint_mode(), 0);
    N::s.constraint_mode(1);
    ok = nobj.randomize();
    `checkd(ok, 1);
    `checkd(nobj.v, 45);
  end

  initial begin
    automatic C c = new;
    automatic D d = new;
    automatic E e = new;
    c.setFromMethod(0);
    `checkd(C::getFromStatic(), 0);
    `checkd(c.s.constraint_mode(), 0);
    c.setFromMethod(1);
    D::s.constraint_mode(0);
    `checkd(C::s.constraint_mode(), 0);
    `checkd(d.s.constraint_mode(), 0);
    d.s.constraint_mode(1);
    `checkd(D::s.constraint_mode(), 1);
    `checkd(E::s.constraint_mode(), 1);
    e.setOther(0);
    `checkd(e.getOther(), 0);
    `checkd(c.s.constraint_mode(), 0);
    `checkd(E::s.constraint_mode(), 1);
    `checkd(e.s.constraint_mode(), 1);
    e.setOther(1);
    `checkd(C::s.constraint_mode(), 1);
  end

  initial begin
    automatic P::PC pc = new;
    automatic Q #(4) q4 = new;
    automatic Q #(5) q5 = new;
    P::PC::s.constraint_mode(0);
    `checkd(pc.s.constraint_mode(), 0);
    pc.s.constraint_mode(1);
    `checkd(P::PC::s.constraint_mode(), 1);
    Q#(4)::s.constraint_mode(0);
    `checkd(Q#(4)::s.constraint_mode(), 0);
    `checkd(q4.s.constraint_mode(), 0);
    `checkd(Q#(5)::s.constraint_mode(), 1);
    `checkd(q5.s.constraint_mode(), 1);
  end

  initial begin
    automatic C c = new;
    automatic D d = new;
    int ok;
    automatic int differ = 0;
    C::s.constraint_mode(0);
    repeat (40) begin
      ok = c.randomize();
      `checkd(ok, 1);
      `checkd(c.y, 3);
      if (c.x != 19) ++differ;
    end
    if (differ == 0) `stop;
    D::s.constraint_mode(1);
    repeat (20) begin
      ok = c.randomize();
      `checkd(ok, 1);
      `checkd(c.x, 19);
      ok = d.randomize();
      `checkd(ok, 1);
      `checkd(d.x, 19);
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2024-2026 Antmicro
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class c1;
      rand int c1_f;
endclass
class c2;
      rand int c2_f;
endclass
localparam int PARAM = 42;
class Cls;
  rand int x;
  int q[$] = {0};
  rand enum {
    ONE_Y,
    TWO_Y
  } y;
  virtual function int get_x();
    return x;
  endfunction
endclass
class SubA extends Cls;
  c1 e = new;
  rand enum {
    AMBIG,
    ONE_A,
    TWO_A
  } en;
  function c1 get_c();
    return e;
  endfunction
  function int op(int v);
    return v + 1;
  endfunction
endclass
class SubB extends Cls;
  int z;
endclass
class SubC extends SubB;
  c2 e = new;
  rand enum {
    AMBIG,
    ONE_B,
    TWO_B
  } en;
  SubA f = new;
  function c2 get_c();
    return e;
  endfunction
  function int op(int v);
    return v - 1;
  endfunction
  function int doit;
    // access ambiguous names so width complains if we miss something
    doit = PARAM;
    if (f.randomize() with { x == local::doit; } != 1) $stop;
    if (f.x != PARAM) $stop;

    f.x = 4;
    x = 5;
    doit = f.randomize() with { x == local::x; };
    if (f.x != x) $stop;

    z = 6;
    doit &= f.randomize() with { x == z; };
    if (f.x != z) $stop;

    doit &= f.randomize() with { e.c1_f == local::e.c2_f; };
    doit &= f.randomize() with { get_x() == local::get_x(); };
    doit &= f.randomize() with { get_c().c1_f == local::get_c().c2_f; };
    doit &= f.randomize() with { (get_c).c1_f == (local::get_c).c2_f; };

    f.y = ONE_Y;
    y = TWO_Y;
    doit &= f.randomize() with { y == local::y; };
    if (f.y != y) $stop;

    f.en = SubA::ONE_A;
    doit &= f.randomize() with { en == AMBIG; };
    if (doit != 1) $stop;
    if (f.en != SubA::AMBIG) $stop;

    doit &= f.randomize() with { x == PARAM; };
    if (doit != 1) $stop;
    if (f.x != PARAM) $stop;

    f.en = SubA::ONE_A;
    doit &= f.randomize() with { en == ONE_A; };
    doit &= f.randomize() with { local::en == local::AMBIG; };
    en = ONE_B;
    doit &= f.randomize() with { local::en == ONE_B; };

    doit &= f.randomize() with { x == local::op(op(0)); };
    if (f.x != 0) $stop;
    doit &= f.randomize() with { x == op(local::op(1)); };
    if (f.x != 1) $stop;
    doit &= f.randomize() with { x == local::op(op(local::op(op(0)))); };
    if (f.x != 0) $stop;
    doit &= f.randomize() with { x == op(local::op(op(local::op(1)))); };
    if (f.x != 1) $stop;
    doit &= f.randomize() with { foreach (q[i]) x == i; };
    if (f.x != 0) $stop;
  endfunction
endclass

// 'local::' only selects the lookup scope, the call is still virtual
class LocalBase;
  Cls c = new;
  virtual function int vf();
    return 1;
  endfunction
  function int doit();
    void'(c.randomize() with { x == local::vf(); });
    return c.x;
  endfunction
endclass
class LocalExt extends LocalBase;
  virtual function int vf();
    return 2;
  endfunction
endclass

// Names declared inside the constraint block take precedence over members of the target
class WithScope;
  rand bit [6:0] x;
  rand bit [3:0] a[4];
  int k = 1;
  int item = 9;
  bit [6:0] tbl[4] = '{1, 2, 3, 4};
  function void doit();
    int ok;
    ok = randomize() with { foreach (tbl[k]) x != tbl[k]; x inside {[1:5]}; };
    `checkd(ok, 1);
    `checkd(x, 5);
    ok = randomize() with { foreach (tbl[k]) int'(x) != this.k; x inside {[1:2]}; };
    `checkd(ok, 1);
    `checkd(x, 2);
  endfunction
endclass

module t;
  SubC obj = new;
  LocalExt lext = new;
  WithScope wscope = new;

  initial begin
    if (obj.doit != 1) $stop;
    if (lext.doit() != 2) $stop;
    wscope.doit();
    begin
      automatic int ok;
      ok = wscope.randomize() with { foreach (tbl[k]) x != tbl[k]; x inside {[1:5]}; };
      `checkd(ok, 1);
      `checkd(wscope.x, 5);
      ok = wscope.randomize() with { foreach (a[k]) a[k] == 4'(k + 3); };
      `checkd(ok, 1);
      `checkd(wscope.a[0], 3);
      `checkd(wscope.a[3], 6);
      `checkd(wscope.k, 1);
      ok = wscope.randomize() with { x == tbl.sum() with (item); };
      `checkd(ok, 1);
      `checkd(wscope.x, 10);
      ok = wscope.randomize() with { foreach (tbl[k]) int'(x) != this.k; x inside {[1:2]}; };
      `checkd(ok, 1);
      `checkd(wscope.x, 2);
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

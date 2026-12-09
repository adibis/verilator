// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2023 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class Foo;
  rand int x;
endclass

class Bar extends Foo;
  rand int y;

  constraint cons_x {x > 0; x < 10;};
  constraint cons_y {y == 10;};
endclass

class Qux extends Bar;
  rand int z;
  rand Bar bar;
  constraint cons_z {z == x || z == y;};

  function new;
    bar = new;
  endfunction

  function void test;
    logic[1:0] ok = 0;
    cons_x.constraint_mode(1);
    if (cons_x.constraint_mode == 0) $stop;
    cons_y.constraint_mode(0);
    if (cons_y.constraint_mode == 1) $stop;
    bar.cons_x.constraint_mode(0);
    if (bar.cons_x.constraint_mode == 1) $stop;
    for (int i = 0; i < 20; ++i) begin
      x = 11;
      y = 12;
      z = 13;
      bar.x = 8;
      bar.y = 9;
      void'(randomize());
      if (x <= 0 || x >= 10) $stop;
      if (y != 10 && y != 12) ok[0] = 1;
      if (z != x && z != y) $stop;
      if (bar.x <= 0 || bar.x >= 10) ok[1] = 1;
      if (bar.y != 10) $stop;
    end
    if (ok != 2'b11) $stop;
    constraint_mode(1);
    if (cons_x.constraint_mode != 1) $stop;
    if (cons_y.constraint_mode != 1) $stop;
    if (cons_z.constraint_mode != 1) $stop;
    x = 14;
    y = 15;
    z = 16;
    void'(randomize());
    if (x <= 0 || x >= 10) $stop;
    if (y != 10) $stop;
    if (z != x && z != y) $stop;
  endfunction
endclass

module t;
  class ModeOther;
    rand bit [6:0] x;
    rand bit [6:0] y;
    constraint c0 {x < 7'd5;}
    constraint c1 {y > 7'd100;}
    function bit other_off(ModeOther o);
      return !o.c0.constraint_mode();
    endfunction
    function void set_other(ModeOther o, bit on);
      o.c1.constraint_mode(on);
    endfunction
  endclass

  class ModeBase;
    rand bit [6:0] x;
    constraint c {x < 7'd10;}
  endclass
  class ModeDerived extends ModeBase;
    constraint c {x > 7'd100;}
  endclass

  class ModeHolder;
    rand ModeOther arr[3];
    ModeOther q[$];
    function new();
      foreach (arr[i]) arr[i] = new;
      q.push_back(arr[0]);
    endfunction
  endclass

  initial begin : query_forms
    automatic ModeOther a = new;
    automatic ModeOther b = new;
    automatic ModeHolder h = new;
    automatic ModeDerived d = new;
    automatic ModeBase bh = d;
    automatic bit on;
    automatic int randomize_result;
    on = a.c0.constraint_mode();
    `checkd(on, 1'b1);
    `checkd(a.c0.constraint_mode() ? 7 : 3, 7);
    `checkd((a.c0.constraint_mode() - 2) < 0, 1'b1);
    b.c0.constraint_mode(0);
    `checkd(!b.c0.constraint_mode(), 1'b1);
    `checkd(a.other_off(b), 1'b1);
    a.set_other(b, 0);
    `checkd(b.c1.constraint_mode(), 0);
    `checkd(a.c1.constraint_mode(), 1);
    repeat (10) begin
      randomize_result = a.randomize() with {x <= 7'(b.c0.constraint_mode() + a.c0.constraint_mode());};
      `checkd(randomize_result, 1);
      if (a.x > 1) `stop;
    end
    bh.c.constraint_mode(0);
    `checkd(d.c.constraint_mode(), 0);
    `checkd(bh.c.constraint_mode(), 0);
    d.c.constraint_mode(1);
    `checkd(bh.c.constraint_mode(), 1);
    randomize_result = bh.randomize();
    `checkd(randomize_result, 1);
    if (d.x <= 7'd100) `stop;
    h.arr[1].c0.constraint_mode(0);
    h.q[0].c1.constraint_mode(0);
    `checkd(h.arr[1].c0.constraint_mode(), 0);
    `checkd(h.arr[2].c0.constraint_mode(), 1);
    `checkd(h.q[0].c1.constraint_mode(), 0);
    `checkd(h.arr[h.arr[2].c0.constraint_mode()].c0.constraint_mode(), 0);
  end

  initial begin
    automatic logic[1:0] ok = 0;
    automatic int res;
    automatic Qux qux = new;
    automatic Bar bar = qux;

    qux.test;

    qux.bar.constraint_mode(1);
    bar.cons_y.constraint_mode(1);
    if (bar.cons_y.constraint_mode == 0) $stop;
    qux.cons_z.constraint_mode(0);
    if (qux.cons_z.constraint_mode == 1) $stop;
    qux.bar.cons_y.constraint_mode(0);
    if (qux.bar.cons_y.constraint_mode == 1) $stop;
    for (int i = 0; i < 20; ++i) begin
       qux.x = 17;
       qux.y = 18;
       qux.z = 19;
       qux.bar.x = 20;
       qux.bar.y = 10;
       void'(bar.randomize());
       if (qux.x <= 0 || qux.x >= 10) $stop;
       if (qux.y != 10 && qux.y != 12) $stop;
       if (qux.z != qux.x && qux.z != qux.y) ok[0] = 1;
       if (qux.bar.x <= 0 || qux.bar.x >= 10) $stop;
       if (qux.bar.y != 10) ok[1] = 1;
       res = qux.randomize() with {z == 100;};
       if (qux.z != 100) $stop;
    end
    if (ok != 2'b11) $stop;

    begin
      qux.cons_z.constraint_mode(1);
      res = (qux.cons_z.constraint_mode() == 1) ? 11 : 22;
      if (res != 11) $stop;
      qux.cons_z.constraint_mode(0);
      res = (qux.cons_z.constraint_mode() == 1) ? 11 : 22;
      if (res != 22) $stop;
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

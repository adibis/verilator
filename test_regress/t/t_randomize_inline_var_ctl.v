// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2024 Antmicro
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class Foo;
  rand int zero;
  int two;
endclass

class Bar extends Foo;
  rand int one;
  static int three;

  function void test;
    logic [1:0] ok = '0;
    zero = 100;
    one = 200;
    two = 300;
    three = 400;
    for (int i = 0; i < 20; i++) begin
      void'(randomize(one));
      if (zero != 100) $stop;
      if (one != 200) ok[0] = 1;
      if (two != 300) $stop;
      if (three != 400) $stop;
    end
    if (!ok[0]) $stop;
    ok = '0;

    if (zero.rand_mode() != 1) $stop;
    if (one.rand_mode() != 1) $stop;
    zero = 500;
    one = 600;
    two = 700;
    three = 800;
    one.rand_mode(0);
    for (int i = 0; i < 20; i++) begin
      void'(randomize(one, two));
      if (zero != 500) $stop;
      if (one != 600) ok[0] = 1;
      if (two != 700) ok[1] = 1;
      if (three != 800) $stop;
    end
    if (one.rand_mode() != 0) $stop;
    one.rand_mode(1);
    if (ok != 'b11) $stop;
  endfunction
endclass

class Baz;
  int four;
  Bar bar;

  function new;
    bar = new;
  endfunction
endclass

class Qux;
  Baz baz;

  function new;
    baz = new;
  endfunction
endclass

class Boo extends Bar;
  rand int five;
endclass

typedef class Pair;

class PairVia;
  static Pair via;
  static Pair next;
endclass

class Pair;
  rand int x;
  rand int y;
  int modes[$];  // 2 * x.rand_mode() + y.rand_mode() as each call sees them

  function void pre_randomize;
    modes.push_back(2 * x.rand_mode() + y.rand_mode());
  endfunction

  function void post_randomize;
    PairVia::via = PairVia::next;
  endfunction

  function int randomize_both;
    return randomize(x) + randomize(y);
  endfunction
endclass

module t;
  initial begin
    automatic Boo boo = new;
    automatic Bar bar = boo;
    automatic Qux qux = new;
    automatic logic [2:0] ok = '0;

    bar.test;

    bar.zero = 1000;
    bar.one = 2000;
    bar.two = 3000;
    bar.three = 4000;
    boo.five = 999999;
    for (int i = 0; i < 20; i++) begin
      automatic int res = bar.randomize(two);
      if (boo.five != 999999) $stop;
    end

    bar.zero = 1000;
    bar.one = 2000;
    bar.two = 3000;
    bar.three = 4000;
    boo.five = 999999;
    for (int i = 0; i < 20; i++) begin
      automatic int res = bar.randomize(two) with {two > 3000 && two < 4000;};
      if (bar.zero != 1000) $stop;
      if (bar.one != 2000) $stop;
      if (!(bar.two > 3000 && bar.two < 4000)) $stop;
      if (bar.three != 4000) $stop;
      if (boo.five != 999999) $stop;
    end

    qux.baz.bar.zero = 5000;
    qux.baz.bar.one = 6000;
    qux.baz.bar.two = 7000;
    qux.baz.bar.three = 8000;
    qux.baz.four = 9000;
    for (int i = 0; i < 20; i++) begin
      void'(qux.randomize(baz));
      if (qux.baz.bar.zero != 5000) $stop;
      if (qux.baz.bar.one != 6000) $stop;
      if (qux.baz.bar.two != 7000) $stop;
      if (qux.baz.bar.three != 8000) $stop;
      if (qux.baz.four != 9000) $stop;
    end
    for (int i = 0; i < 20; i++) begin
      void'(qux.randomize(baz.bar));
      if (qux.baz.bar.zero != 5000) ok[0] = 1;
      if (qux.baz.bar.one != 6000) ok[1] = 1;
      if (qux.baz.bar.two != 7000) $stop;
      if (qux.baz.bar.three != 8000) $stop;
      if (qux.baz.four != 9000) $stop;
    end
    if (!ok[0]) $stop;
    if (!ok[1]) $stop;
    ok = '0;
    qux.baz.bar.zero = 10000;
    qux.baz.bar.one = 20000;
    for (int i = 0; i < 20; i++) begin
      void'(qux.randomize(baz.four));
      if (qux.baz.bar.zero != 10000) $stop;
      if (qux.baz.bar.one != 20000) $stop;
      if (qux.baz.bar.two != 7000) $stop;
      if (qux.baz.bar.three != 8000) $stop;
      if (qux.baz.four != 9000) ok[0] = 1;
    end
    if (!ok[0]) $stop;
    ok = '0;
    qux.baz.four = 30000;
    for (int i = 0; i < 20; i++) begin
      void'(qux.randomize(baz.bar, qux.baz.bar.one, baz.four));
      if (qux.baz.bar.zero != 10000) ok[0] = 1;
      if (qux.baz.bar.one != 20000) ok[1] = 1;
      if (qux.baz.bar.two != 7000) $stop;
      if (qux.baz.bar.three != 8000) $stop;
      if (qux.baz.four != 30000) ok[2] = 1;
    end
    if (ok != 'b111) $stop;

    begin
      automatic Pair p = new;
      automatic Pair q = new;
      automatic int n;
      // Each call randomizes only the variables it lists
      n = p.randomize(x) + p.randomize(y);
      `checkd(n, 2);
      `checkd(p.modes[0], 2);
      `checkd(p.modes[1], 1);
      `checkd(p.randomize_both(), 2);
      `checkd(p.modes[2], 2);
      `checkd(p.modes[3], 1);
      // Code after the call sees the modes of the user
      if (p.randomize(x) != 0) `checkd(p.y.rand_mode(), 1);
      n = 1;
      case (n)
        p.randomize(x): n = p.y.rand_mode();
        default: n = -1;
      endcase
      `checkd(n, 1);
      n = 0;
      while (n < 3 && p.randomize(y) != 0) n++;
      `checkd(p.x.rand_mode(), 1);
      // The modes are restored in the object the call randomized
      p.x.rand_mode(1);
      q.x.rand_mode(0);
      PairVia::via = p;
      PairVia::next = q;
      n = PairVia::via.randomize(y);
      `checkd(n, 1);
      `checkd(p.x.rand_mode(), 1);
      `checkd(q.x.rand_mode(), 0);
      `checkd(q.y.rand_mode(), 1);
      // A call in a unique if condition runs once
      p.modes.delete();
      n = 0;
      unique if (n == 5) n = 1;
      else if (p.randomize(x) != 0) n = 2;
      `checkd(n, 2);
      `checkd(p.modes.size(), 1);
      // The modes are restored after a call in a sampled value function
      n = $sampled(p.randomize(x));
      `checkd(p.y.rand_mode(), 1);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

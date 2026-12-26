// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2024 Antmicro
// SPDX-License-Identifier: CC0-1.0

class Foo;
  rand int a;
  rand int b;
endclass

class Bar;
  rand int x;
  rand Foo foo;

  constraint x_gt_0 {x > 0;}
  ;

  function new;
    foo = new;
  endfunction
endclass

class Qux extends Bar;
  rand int y;
  constraint y_gt_x {y > x;}
  ;
  constraint y_lt_10 {y < 10;}
  ;

  function bit get_rand_mode();
    return bit'(y.rand_mode());
  endfunction

  function void test;
    logic ok = 0;
    x.rand_mode(1);
    if (x.rand_mode != 1) $stop;  // Note no rand_mode parens
    if (get_rand_mode() != 1) $stop;
    y.rand_mode(0);
    if (y.rand_mode() != 0) $stop;  // Note has rand_mode parens

    foo.a.rand_mode(0);
    if (foo.a.rand_mode != 0) $stop;  // Note no rand_mode parens
    foo.b.rand_mode(1);
    if (foo.b.rand_mode() != 1) $stop;  // Note has rand_mode parens

    for (int i = 0; i < 20; ++i) begin
      x = 4;
      y = 8;
      foo.a = 15;
      foo.b = 16;
      void'(randomize());
      if (x >= y) $stop;
      if (x != 4) ok = 1;
      if (y != 8) $stop;
      if (foo.a != 15) $stop;
      if (foo.b != 16) ok = 1;
    end
    if (!ok) $stop;
    foo.b = 16;
    foo.rand_mode(0);
    if (foo.rand_mode == 1) $stop;
    if (foo.a.rand_mode == 1) $stop;
    if (foo.b.rand_mode == 0) $stop;
    void'(randomize());
    if (foo.a != 15) $stop;
    if (foo.b != 16) $stop;
    ok = 0;
    foo.rand_mode(1);
    if (foo.rand_mode == 0) $stop;
    for (int i = 0; i < 20; ++i) begin
      foo.a = 23;
      foo.b = 42;
      void'(randomize());
      if (foo.a != 23) $stop;
      if (foo.b != 42) ok = 1;
    end
    if (!ok) $stop;
  endfunction
endclass

class Baz;
  Qux qux;

  function new();
    qux = new;
  endfunction

  function void test;
    qux.x = 42;
    qux.rand_mode(0);
    if (qux.x.rand_mode == 1) $stop;
    void'(qux.randomize());
    if (qux.x != 42) $stop;
  endfunction
endclass

class Quux;
  rand int x;
endclass

class Bounded;
  rand int w;
  constraint c_w {w < 10;}
endclass

// Handles with escaped names, and with names holding the separator of nested constraint names
class Wrapper;
  rand Bounded \b.d ;
  rand Bounded b__DT__d;

  function new;
    \b.d = new;
    b__DT__d = new;
  endfunction
endclass

class Outer;
  rand Wrapper \w.r ;

  function new;
    \w.r = new;
  endfunction
endclass

class HandleBase;
  rand Bounded based;

  function new;
    based = new;
  endfunction
endclass

class HandleDerived extends HandleBase;
  rand int z;
  constraint c_z {z < 5;}
endclass

class Bank;
  rand bit [7:0] samples[2];
endclass

class Reader;
  rand Bank bank;
  rand bit [7:0] value;
  constraint c_value {value == bank.samples[1];}

  function new;
    bank = new;
  endfunction
endclass

class Pair;
  rand int a;
  rand int b;
  constraint c_ab {
    a inside {[1 : 1000]};
    b inside {[1 : 1000]};
  }
endclass

class PairHolder;
  rand Pair pair;
  rand int z;
  constraint c_z {
    pair.b == z + 1;
    z inside {[1 : 100]};
  }

  function new;
    pair = new;
  endfunction
endclass

// A handle whose rand_mode is off leaves the members of its object as state, and the
// constraints of its object out of the solve
class Holder;
  rand Foo foo;
  rand Bounded bounded;
  rand int z;
  constraint c_foo {
    foo.a dist {
      5 := 9,
      10 := 1
    };
    z > foo.a;
    z < foo.a + 4;
  }

  function new;
    foo = new;
    bounded = new;
  endfunction
endclass

module t;
  initial begin
    automatic logic ok = 0;
    automatic int res;
    automatic Baz baz = new;
    automatic Qux qux = new;
    automatic Quux quux = new;

    baz.test;
    qux.test;

    qux.x.rand_mode(0);
    if (qux.x.rand_mode == 1) $stop;
    qux.y.rand_mode(1);
    if (qux.y.rand_mode == 0) $stop;
    qux.foo.a.rand_mode(1);
    if (qux.foo.a.rand_mode == 0) $stop;
    qux.foo.b.rand_mode(0);
    if (qux.foo.b.rand_mode == 1) $stop;
    for (int i = 0; i < 20; ++i) begin
      qux.x = 5;
      qux.y = 8;
      qux.foo.a = 13;
      qux.foo.b = 21;
      res = qux.randomize() with {y > 5;};
      if (qux.x >= qux.y) $stop;
      if (qux.y <= 5) $stop;
      if (qux.x != 5) $stop;
      if (qux.y != 8) ok = 1;
      if (qux.foo.a != 13) ok = 1;
      if (qux.foo.b != 21) $stop;
    end
    if (!ok) $stop;

    quux.x.rand_mode(0);
    quux.x = 1000;
    res = quux.randomize() with {x != 1000;};
    if (quux.x != 1000) $stop;
    quux.rand_mode(1);
    res = quux.randomize() with {x != 1000;};
    if (quux.x == 1000) $stop;

    qux.x = 1024;
    qux.y = 512;
    qux.rand_mode(0);
    if (qux.randomize() == 1) $stop;

    begin
      automatic Holder holder = new;
      holder.foo.rand_mode(0);
      holder.foo.a = 5;
      holder.foo.b = 77;
      for (int i = 0; i < 10; ++i) begin
        res = holder.randomize();
        if (res != 1 || holder.foo.a != 5 || holder.foo.b != 77) $stop;
        if (holder.z <= 5 || holder.z >= 9) $stop;
      end
      holder.foo.a = 7;
      if (holder.randomize() != 0) $stop;
      if (holder.foo.a != 7) $stop;
      holder.foo.rand_mode(1);
      holder.bounded.rand_mode(0);
      holder.bounded.w = 77;
      holder.foo.a = 5;
      if (holder.randomize() != 1 || holder.bounded.w != 77) $stop;
      holder.bounded.rand_mode(1);
      if (holder.randomize() != 1 || holder.bounded.w >= 10) $stop;
      // randomize() with arguments leaves the object of an unlisted handle as state
      holder.foo.a = 5;
      holder.foo.b = 77;
      for (int i = 0; i < 10; ++i) begin
        res = holder.randomize(z);
        if (res != 1 || holder.foo.a != 5 || holder.foo.b != 77) $stop;
        if (holder.z <= 5 || holder.z >= 9) $stop;
      end
      holder.foo.a = 7;
      if (holder.randomize(z) != 0) $stop;
      if (holder.foo.a != 7) $stop;
      for (int i = 0; i < 10; ++i) begin
        res = holder.randomize();
        if (res != 1 || !(holder.foo.a inside {5, 10})) $stop;
        if (holder.z <= holder.foo.a || holder.z >= holder.foo.a + 4) $stop;
      end
    end

    begin
      automatic Outer outer = new;
      outer.\w.r .\b.d .rand_mode(0);
      outer.\w.r .\b.d .w = 77;
      outer.\w.r .b__DT__d.w = 88;
      if (outer.randomize() != 1 || outer.\w.r .\b.d .w != 77) $stop;
      if (outer.\w.r .b__DT__d.w >= 10) $stop;
      outer.\w.r .\b.d .rand_mode(1);
      outer.\w.r .b__DT__d.rand_mode(0);
      outer.\w.r .b__DT__d.w = 88;
      if (outer.randomize() != 1 || outer.\w.r .b__DT__d.w != 88) $stop;
      if (outer.\w.r .\b.d .w >= 10) $stop;
      outer.\w.r .b__DT__d.rand_mode(1);
      outer.\w.r .rand_mode(0);
      outer.\w.r .\b.d .w = 77;
      outer.\w.r .b__DT__d.w = 88;
      if (outer.randomize() != 1 || outer.\w.r .\b.d .w != 77) $stop;
      if (outer.\w.r .b__DT__d.w != 88) $stop;
    end

    begin
      // The handle is inherited
      automatic HandleDerived derived = new;
      derived.based.rand_mode(0);
      derived.based.w = 77;
      if (derived.randomize() != 1 || derived.based.w != 77 || derived.z >= 5) $stop;
      derived.based.rand_mode(1);
      if (derived.randomize() != 1 || derived.based.w >= 10) $stop;
    end

    begin
      automatic Reader reader = new;
      reader.bank.samples = '{8'd3, 8'd9};
      reader.bank.rand_mode(0);
      reader.bank.samples.rand_mode(0);
      if (reader.randomize() != 1 || reader.value != 8'd9) $stop;
      if (reader.bank.samples[0] != 8'd3 || reader.bank.samples[1] != 8'd9) $stop;
    end

    begin
      automatic PairHolder pairHolder = new;
      automatic Pair pair = pairHolder.pair;
      // The object is also randomized on its own, with arguments
      pair.b = 500;
      if (pair.randomize(a) != 1 || pair.b != 500) $stop;
      pair.a = 7;
      pair.b = 50;
      if (pairHolder.randomize(z) != 1 || pairHolder.z != 49) $stop;
      if (pair.a != 7 || pair.b != 50) $stop;
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

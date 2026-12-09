// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2024 Antmicro
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkh(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got='h%x exp='h%x\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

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

typedef struct {
  rand bit [2:0] f;
  bit [4:0] g;
} unpacked_t;

class UnpackedBase;
  rand int m_base;
endclass

class UnpackedDerived extends UnpackedBase;
  rand bit [6:0] m_int;
  rand unpacked_t m_unpacked;
  constraint c_unpacked {m_unpacked.f < 6;}
endclass

typedef struct {rand bit [6:0] f;} field_t;

class FieldArray;
  rand field_t fa[3:1];
  rand field_t fq[$];
  rand field_t fm[int];
endclass

class FieldArrayOwner;
  rand FieldArray h = new;
  rand bit [6:0] y;
  rand bit [6:0] zq;
  rand bit [6:0] zm;
  constraint c {
    y == h.fa[2].f;
    zq == h.fq[1].f;
    zm == h.fm[5].f;
  }
endclass

class SameNameStatic;
  static rand bit [6:0] fa;
  rand bit [6:0] cy;
  constraint c {cy == fa;}
endclass

class SameNameOwner;
  rand field_t fa[2];
  rand SameNameStatic h = new;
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

    begin
      automatic FieldArrayOwner owner = new;
      owner.h.fa[2].f = 45;
      owner.h.fq = '{'{f: 5}, '{f: 46}};
      owner.h.fm[5] = '{f: 47};
      owner.h.fa.rand_mode(0);
      owner.h.fq.rand_mode(0);
      owner.h.fm.rand_mode(0);
      for (int i = 0; i < 5; ++i) begin
        if (owner.randomize() != 1) $stop;
        if (owner.y != 45 || owner.zq != 46 || owner.zm != 47) $stop;
        if (owner.h.fa[2].f != 45 || owner.h.fq[1].f != 46 || owner.h.fm[5].f != 47) $stop;
      end
      ok = 0;
      owner.h.fa.rand_mode(1);
      for (int i = 0; i < 20; ++i) begin
        if (owner.randomize() != 1) $stop;
        if (owner.y != owner.h.fa[2].f) $stop;
        if (owner.h.fa[2].f != 45) ok = 1;
      end
      if (!ok) $stop;
    end

    begin
      automatic SameNameOwner owner = new;
      owner.fa[0].f = 101;
      SameNameStatic::fa = 55;
      owner.h.fa.rand_mode(0);
      ok = 0;
      for (int i = 0; i < 20; ++i) begin
        if (owner.randomize() != 1) $stop;
        if (SameNameStatic::fa != 55) $stop;
        if (owner.h.cy != 55) $stop;
        if (owner.fa[0].f != 101) ok = 1;
      end
      if (!ok) $stop;
    end

    qux.x = 1024;
    qux.y = 512;
    qux.rand_mode(0);
    if (qux.randomize() == 1) $stop;

    begin
      // Object rand_mode() through a base class handle, with an unpacked struct member derived
      automatic UnpackedDerived ud = new;
      automatic UnpackedBase ub = ud;
      ub.rand_mode(0);
      ud.m_base = 5;
      ud.m_int = 7'd12;
      for (int i = 0; i < 20; ++i) begin
        res = ub.randomize();
        `checkh(res, 1);
        `checkh(ud.m_base, 5);
        `checkh(ud.m_int, 7'd12);
      end
      ub.rand_mode(1);
      res = ud.randomize();
      `checkh(res, 1);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

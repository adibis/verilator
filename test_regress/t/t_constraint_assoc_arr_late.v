// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// Elements of a random associative array whose keys are added after the object
// is constructed are random variables of the next randomize() (IEEE 1800-2023 18.4)

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0)
// verilog_format: on

class Keys;
  rand bit [6:0] si[int];
  rand bit [14:0] st[string];
  constraint c {
    foreach (si[k]) si[k] == 7'(k + 3);
    foreach (st[k]) st[k] == 15'(k.len() * 100);
  }
endclass

class Churn;
  rand bit [6:0] a[int];
  rand bit [1:0] w[int];
  int added = 0;
  constraint c {
    foreach (a[k]) a[k] inside {[10 : 20]};
    a[4] == 15;
    unique {w};
  }
  function void pre_randomize;
    a[100 + added] = 0;
    ++added;
  endfunction
endclass

class Base;
  rand bit [6:0] b[int], y;
  constraint by {y < 10;}
endclass

class Derived extends Base;
  rand bit [6:0] y, dv;
  constraint d {
    foreach (b[k]) b[k] == 7'(k * 2);
    dv == 9;
  }
endclass

class Derived2 extends Derived;
  constraint d2 {foreach (b[k]) b[k] != 1;}
endclass

class Sibling extends Base;
  constraint s {foreach (b[k]) b[k] == 7'(k + 5);}
endclass

class Sub;
  rand bit [6:0] s[int];
  constraint cs {foreach (s[k]) s[k] inside {[3 : 4]};}
endclass

class Top;
  rand Sub o = new;
  constraint ct {foreach (o.s[k]) o.s[k] != 4;}
endclass

class Modes;
  rand bit [6:0] m[int], x;
  randc bit [1:0] rc[int];
  static rand bit [14:0] sm[int];
  constraint c {foreach (m[k]) m[k] == x;}
  constraint s {foreach (sm[k]) sm[k] <= 15'd30000;}
  constraint r {foreach (rc[k]) rc[k] != 0;}
endclass

typedef struct {
  rand bit [6:0] f;
  rand bit [32:0] g;
} pair_t;

typedef struct {
  rand pair_t p;
  rand bit [4:0] h;
} nest_t;

typedef struct {
  rand bit [6:0] f;
  rand bit [4:0] a[3];
  rand bit [3:0] q[$];
  rand bit [3:0] m[string];
} arrays_t;

typedef struct {rand pair_t m[int];} outer_t;

class Structs;
  rand pair_t ps[int], pk[string];
  rand nest_t ns[longint];
  rand arrays_t as[int];
  rand outer_t os[int];
  rand pair_t sz[int] = '{11: '{default: 0}};
  constraint c {
    foreach (ps[k]) {
      ps[k].f == 7'(k + 1);
      ps[k].g == 33'(k) * 2;
    }
    foreach (pk[k]) pk[k].f == 7'(k.len());
    foreach (ns[k]) {
      ns[k].p.f == 7'(k);
      ns[k].h == 5'(k + 2);
    }
    foreach (as[k]) {
      as[k].f == 7'(k);
      as[k].a[1] == 5'(k + 1);
    }
    foreach (os[k]) foreach (os[k].m[j]) os[k].m[j].f == 7'(k + j);
    sz.size() == 2;
    foreach (sz[k]) sz[k].f == 7'(k + 50);
  }
endclass

class DerivedStructs extends Structs;
  constraint d {foreach (ps[k]) ps[k].f != 0;}
endclass

class UniqueStructs;
  rand pair_t uq[string] = '{"abcdefghijklmnop_1": '{default: 0}};
  constraint c {
    unique {uq};
    foreach (uq[k]) uq[k].f inside {[1 : 9]};
  }
endclass

class LinkedStructs;
  rand pair_t sp[int] = '{0: '{default: 0}};
  rand bit [6:0] x;
  constraint c {
    x inside {[1 : 9]};
    sp[0].f == x;
  }
endclass

typedef enum bit [2:0] {
  EA = 1,
  EB = 3
} e_t;

typedef struct {rand bit [6:0] f;} one_t;

class Kept;
  rand bit [6:0] g[2];
  bit [6:0] st[int];
  rand bit [6:0] m2[int][int] = '{1: '{2: 0}}, ri[int], xi;
  static rand bit [6:0] sa[int];
  rand e_t ev[int] = '{4: EA};
  rand one_t so;
  constraint u {unique {g, st};}
  constraint c {
    m2[1][2] == 3;
    foreach (sa[k]) sa[k] < 5;
    foreach (ev[k]) ev[k] == EB;
    xi == 37;
    xi == ri[32'(xi) - 36];
    so.f == 4;
  }
endclass

class Copied;
  rand bit [6:0] cp[int] = '{2: 0};
  constraint c {foreach (cp[k]) cp[k] == 7'(k);}
endclass

typedef struct packed {
  bit [3:0] hi;
  bit [2:0] lo;
} packed_t;

typedef struct {
  rand bit [6:0] f;
  rand bit [6:0] m[string];
  rand bit [3:0] d[];
  bit [6:0] n;
  rand e_t e;
} members_t;

typedef struct {
  randc bit [1:0] r;
  rand bit [3:0] g;
} cyclic_t;

typedef struct {
  rand bit [6:0] f;
  rand e_t e;
} enums_t;

class Members;
  rand packed_t pp[int];
  rand members_t ms[int];
  rand cyclic_t cs[int];
  rand enums_t es[int];
  constraint c {
    foreach (pp[k]) pp[k].lo == 3'(k);
    foreach (ms[k]) ms[k].f == 4;
    foreach (cs[k]) cs[k].g == 4'(k);
    foreach (es[k]) es[k].f == 7'(k);
  }
  function new;
    ms[1].f = 0;
    cs[5].g = 0;
    es[6].f = 0;
  endfunction
endclass

class Reduced;
  rand bit [6:0] r1[int] = '{1: 0}, r2[int] = '{1: 0}, r3[int] = '{1: 0};
  rand bit [6:0] r4[string] = '{"a": 0}, s1, s2, s3, s4;
  constraint c {
    s1 == r1.sum();
    s2 == r2.xor();
    s3 == r3.sum() with (item * 2);
    s4 inside {r4};
  }
endclass

class Linked;
  rand bit [7:0] a[int] = '{0: 0, 1: 0}, s[string] = '{"x": 0}, z[int] = '{0: 0}, x;
  int n = 1;
  constraint c {
    x inside {[1 : 9]};
    foreach (a[i]) a[i] == x;
    foreach (s[i]) s[i] == x;
    z.size() == n;
    foreach (z[i]) z[i] == x;
  }
endclass

class RcSub;
  randc bit [1:0] r;
  constraint rs {r != 3;}
endclass

class RcTop;
  rand RcSub h = new;
  constraint c {h.r != 0;}
endclass

module t;
  initial begin
    automatic Keys keys = new;
    automatic Churn churn = new;
    automatic Derived derived = new;
    automatic Modes modes = new;
    automatic Derived2 derived2 = new;
    automatic Sibling sibling = new;
    automatic Top top = new;
    automatic Base base = new;
    automatic Kept kept;
    automatic RcTop rct = new;
    automatic Copied copied = new, copy;
    automatic Linked linked = new, big = new;
    automatic Reduced reduced = new;
    automatic DerivedStructs structs = new;
    automatic LinkedStructs linkeds = new, bigs = new;
    automatic Members members = new;
    automatic UniqueStructs uniques = new;
    automatic outer_t outer;
    automatic int ok;

    keys.si = '{-9: 0, 40: 0};
    keys.st = '{"ab": 0, "abcdefghijklmnop": 0};
    ok = keys.randomize();
    `checkd(ok, 1);
    `checkd(keys.si[-9], 7'(-6));
    `checkd(keys.si[40], 43);
    `checkd(keys.st["ab"], 200);
    `checkd(keys.st["abcdefghijklmnop"], 1600);

    churn.a = '{4: 0, -8: 0};
    for (int i = 0; i < 4; ++i) churn.w[i * 5] = 0;
    repeat (3) begin
      ok = churn.randomize();
      `checkd(ok, 1);
      foreach (churn.a[k]) if (churn.a[k] < 10 || churn.a[k] > 20) `stop;
      `checkd(churn.a[4], 15);
      foreach (churn.w[i]) foreach (churn.w[j]) if (i < j && churn.w[i] == churn.w[j]) `stop;
      churn.a.delete(-8);
      churn.a[-30] = 0;
      churn.w.delete(5);
      churn.w[7] = 0;
    end
    `checkd(churn.a.size(), 5);
    ok = churn.randomize() with {unique {w};};
    `checkd(ok, 1);
    foreach (churn.w[i]) foreach (churn.w[j]) if (i < j && churn.w[i] == churn.w[j]) `stop;

    derived.b = '{3: 0, -5: 0};
    ok = derived.randomize();
    `checkd(ok, 1);
    `checkd(derived.b[3], 6);
    `checkd(derived.b[-5], 7'(-10));
    derived.b.delete(3);
    ok = derived.randomize();
    `checkd(ok, 1);
    `checkd(derived.b[-5], 7'(-10));
    `checkd(derived.dv, 9);

    derived2.b[4] = 0;
    sibling.b[4] = 0;
    top.o.s[4] = 0;
    ok = derived2.randomize();
    `checkd(ok, 1);
    `checkd(derived2.b[4], 8);
    ok = sibling.randomize();
    `checkd(ok, 1);
    `checkd(sibling.b[4], 9);
    ok = top.randomize();
    `checkd(ok, 1);
    `checkd(top.o.s[4], 3);
    top.o.s[9] = 0;
    ok = top.o.randomize();
    `checkd(ok, 1);
    if (top.o.s[9] < 3 || top.o.s[9] > 4) `stop;
    base.b[1] = 0;
    ok = base.randomize();
    `checkd(ok, 1);
    base.b.delete(1);
    ok = base.randomize();
    `checkd(ok, 1);
    `checkd(base.b.size(), 0);

    modes.m = '{1: 0, 2: 0};
    modes.rc[5] = 0;
    ok = modes.randomize() with {x == 33;};
    `checkd(ok, 1);
    `checkd(modes.m[1], 33);
    `checkd(modes.m[2], 33);
    if (modes.rc[5] == 0) `stop;
    modes.m.rand_mode(0);
    ok = modes.randomize();
    `checkd(ok, 1);
    `checkd(modes.x, 33);
    modes.m.rand_mode(1);
    modes.m[3] = 0;
    Modes::sm[8] = 9;
    ok = modes.randomize(x, m);
    `checkd(ok, 1);
    `checkd(modes.m[3], modes.x);
    `checkd(Modes::sm[8], 9);

    structs.ps = '{3: '{default: 0}, -4: '{default: 0}};
    structs.pk["abc"] = '{default: 0};
    structs.ns[64'h1_0000_0005] = '{default: 0};
    structs.as[6] = '{f: 0, a: '{default: 0}, q: '{4'd1, 4'd2}, m: '{"key": 0}};
    outer.m = '{2: '{default: 0}, -1: '{default: 0}};
    structs.os[3] = outer;
    structs.sz[-7] = '{default: 0};
    ok = structs.randomize();
    `checkd(ok, 1);
    `checkd(structs.ps[3].f, 4);
    `checkd(structs.ps[3].g, 6);
    `checkd(structs.ps[-4].f, 7'(-3));
    `checkd(structs.pk["abc"].f, 3);
    `checkd(structs.ns[64'h1_0000_0005].p.f, 5);
    `checkd(structs.ns[64'h1_0000_0005].h, 7);
    `checkd(structs.as[6].f, 6);
    `checkd(structs.as[6].a[1], 7);
    `checkd(structs.as[6].q.size(), 2);
    `checkd(structs.as[6].m.size(), 1);
    `checkd(structs.os[3].m[2].f, 5);
    `checkd(structs.os[3].m[-1].f, 2);
    `checkd(structs.sz[-7].f, 43);
    `checkd(structs.sz[11].f, 61);
    structs.ps.delete(-4);
    structs.ps[9] = '{default: 0};
    ok = structs.randomize() with {ps[9].g == 18;};
    `checkd(ok, 1);
    `checkd(structs.ps.size(), 2);
    `checkd(structs.ps[9].f, 10);
    structs.ps.rand_mode(0);
    structs.ps[20] = '{f: 21, g: 40};
    ok = structs.randomize();
    `checkd(ok, 1);
    `checkd(structs.ps[20].g, 40);
    for (int k = 100; k < 170; ++k) bigs.sp[k] = '{default: 0};
    ok = bigs.randomize();
    `checkd(ok, 1);
    `checkd(bigs.sp[0].f, bigs.x);
    ok = linkeds.randomize();
    `checkd(ok, 1);
    for (int k = 100; k < 170; ++k) linkeds.sp[k] = '{default: 0};
    ok = linkeds.randomize();
    `checkd(ok, 1);
    `checkd(linkeds.sp[0].f, linkeds.x);

    keys.st[$sformatf("%c%s", 8'h00, "z")] = 0;
    ok = keys.randomize();
    `checkd(ok, 1);

    Kept::sa[3] = 9;
    kept = new;
    kept.st[-2] = 4;
    kept.ri[0] = 6;
    kept.ri[1] = 37;
    ok = kept.randomize();
    `checkd(ok, 1);
    `checkd(kept.st[-2], 4);
    `checkd(kept.m2[1][2], 3);
    if (Kept::sa[3] >= 5) `stop;
    `checkd(kept.ev[4], EB);
    `checkd(kept.ri[1], 37);
    `checkd(kept.so.f, 4);
    ok = rct.randomize() with {h.r != 1;};
    `checkd(ok, 1);
    `checkd(rct.h.r, 2);
    for (int k = 100; k < 170; ++k) big.a[k] = 0;
    ok = big.randomize();
    `checkd(ok, 1);
    `checkd(big.a[0], big.x);
    ok = linked.randomize();
    `checkd(ok, 1);
    for (int k = 100; k < 170; ++k) linked.a[k] = 0;
    linked.s["abcdefghijklmnopqrs"] = 0;
    linked.z[5] = 0;
    linked.n = 2;
    ok = linked.randomize();
    `checkd(ok, 1);
    `checkd(linked.a[0], linked.x);
    `checkd(linked.a[1], linked.x);
    `checkd(linked.s["x"], linked.x);
    `checkd(linked.z[5], linked.x);
    members.pp[3] = '0;
    members.pp.rand_mode(1);
    ok = members.randomize();
    `checkd(ok, 1);
    `checkd(members.pp[3].lo, 3);
    `checkd(members.ms[1].f, 4);
    `checkd(members.cs[5].g, 5);
    `checkd(members.es[6].f, 6);
    uniques.uq["abcdefghijklmnop_2"] = '{default: 0};
    ok = uniques.randomize();
    `checkd(ok, 1);
    if (uniques.uq["abcdefghijklmnop_1"].f < 1 || uniques.uq["abcdefghijklmnop_1"].f > 9) `stop;
    reduced.r1[9] = 0;
    reduced.r2[9] = 0;
    reduced.r3[9] = 0;
    reduced.r4["z"] = 0;
    repeat (3) begin
      ok = reduced.randomize();
      `checkd(ok, 1);
      `checkd(reduced.s1, 7'(reduced.r1[1] + reduced.r1[9]));
      `checkd(reduced.s2, reduced.r2[1] ^ reduced.r2[9]);
      `checkd(reduced.s3, 7'(reduced.r3[1] * 2 + reduced.r3[9] * 2));
      if (reduced.s4 != reduced.r4["a"] && reduced.s4 != reduced.r4["z"]) `stop;
    end
    copy = new copied;
    ok = copy.randomize();
    `checkd(ok, 1);
    `checkd(copy.cp[2], 2);

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

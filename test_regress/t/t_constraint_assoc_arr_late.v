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

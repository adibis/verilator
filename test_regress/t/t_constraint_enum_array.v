// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

typedef enum bit [2:0] {A = 1, B = 3, D = 6} e3_t;
typedef enum bit {ONLY = 1} e1_t;
typedef enum bit [1:0] {Q0, Q1, Q2, Q3} e2_t;
typedef enum bit [32:0] {W0 = 33'd3, W1 = 33'h1_ffff_fff0} e33_t;
typedef enum bit [64:0] {X0 = 65'd2, X1 = 65'h1_0000_0000_0000_0003} e65_t;

class Fixed;
  rand e3_t f[3];
  rand e3_t r[3:1];
  rand e3_t m[2][1:3];
  rand e1_t one[2];
  rand e2_t full[2];
  rand e33_t w[2];
  rand e65_t x[2];
  constraint c {
    f[0] != A;
    r[3] != B;
    foreach (m[i, j]) m[i][j] != D;
    one[1] == ONLY;
    full[0] != Q0;
    w[0] != W1;
    x[1] != X0;
  }
endclass

class Dynamic;
  rand e3_t d[];
  rand e3_t q[$];
  rand e3_t a[int];
  rand e3_t fq[2][$];
  constraint c {
    d.size() == 4;
    foreach (d[i]) d[i] != A;
    q[1] != B;
    a[-5] != D;
    fq[1][0] != B;
  }
endclass

class UniqueSum;
  rand e3_t u[3];
  rand e3_t v[4];
  constraint c {
    unique {u};
    v.sum() with (int'(item == D)) == 1;
  }
endclass

class State;
  rand e3_t f[2];
  rand e3_t n[2][byte];
  rand bit [3:0] x;
  constraint c { f[0] != A; }
  constraint cn { n[0][7] != A; }
  constraint cx { x == 1; }
endclass

module t;
  initial begin
    automatic Fixed fx = new;
    automatic Dynamic dy = new;
    automatic UniqueSum us = new;
    int ok;
    bit seen[e3_t];

    dy.q = '{A, A, A};
    dy.a[-5] = A;
    dy.a[9] = A;
    dy.fq[0] = '{A};
    dy.fq[1] = '{A, A};
    repeat (20) begin
      ok = fx.randomize();
      `checkd(ok, 1);
      foreach (fx.f[i]) `checkd(fx.f[i] inside {A, B, D}, 1);
      foreach (fx.r[i]) `checkd(fx.r[i] inside {A, B, D}, 1);
      foreach (fx.m[i, j]) `checkd(fx.m[i][j] inside {A, B}, 1);
      foreach (fx.one[i]) `checkd(fx.one[i], ONLY);
      `checkd(fx.full[0] != Q0, 1);
      `checkd(fx.w[0], W0);
      `checkd(fx.w[1] inside {W0, W1}, 1);
      `checkd(fx.x[0] inside {X0, X1}, 1);
      `checkd(fx.x[1], X1);
      `checkd(fx.f[0] != A && fx.r[3] != B, 1);
      seen[fx.f[1]] = 1;
      seen[fx.f[2]] = 1;

      ok = dy.randomize();
      `checkd(ok, 1);
      `checkd(dy.d.size(), 4);
      foreach (dy.d[i]) `checkd(dy.d[i] inside {B, D}, 1);
      foreach (dy.q[i]) `checkd(dy.q[i] inside {A, B, D}, 1);
      foreach (dy.a[i]) `checkd(dy.a[i] inside {A, B, D}, 1);
      foreach (dy.fq[i, j]) `checkd(dy.fq[i][j] inside {A, B, D}, 1);
      `checkd(dy.q[1] != B, 1);
      `checkd(dy.a[-5] != D, 1);
      `checkd(dy.fq[1][0] != B, 1);

      ok = us.randomize();
      `checkd(ok, 1);
      foreach (us.u[i]) `checkd(us.u[i] inside {A, B, D}, 1);
      `checkd(us.u[0] != us.u[1] && us.u[1] != us.u[2] && us.u[0] != us.u[2], 1);
      foreach (us.v[i]) `checkd(us.v[i] inside {A, B, D}, 1);
      `checkd(us.v.sum() with (int'(item == D)), 1);
    end
    `checkd(seen.size(), 3);

    begin
      automatic State st = new;
      st.n[0][7] = B;
      st.cn.constraint_mode(0);
      st.c.constraint_mode(0);
      ok = st.randomize();
      `checkd(ok, 1);
      `checkd(st.x, 1);
      st.c.constraint_mode(1);
      st.f = '{e3_t'(0), e3_t'(5)};
      st.f.rand_mode(0);
      ok = st.randomize();
      `checkd(ok, 1);
      `checkd(st.f[1], 5);
      ok = st.randomize(x);
      `checkd(ok, 1);
      `checkd(st.f[1], 5);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

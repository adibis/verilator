// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// Selects at positions the solver picks (IEEE 1800-2023 18.5)
class Forms;
  rand bit [14:0] bv;
  rand bit [3:0] b;
  rand bit [7:0] pv, mv, sv;
  rand bit [2:0] p, m;
  static rand bit [2:0] s;
  rand bit [3:0][7:0] pa;
  rand bit [3:0][3:0][1:0] pb;
  rand bit [1:0] e, r, c;
  rand bit [6:0] iv;
  rand int si;
  constraint c_forms {
    bv == 15'h0400;
    bv[b] == 1'b1;
    pv == 8'h30;
    pv[p+:2] == 2'b11;
    mv == 8'h30;
    mv[m-:2] == 2'b11;
    sv == 8'h08;
    sv[s] == 1'b1;
    pa == 32'h00ab_0000;
    pa[e] == 8'hab;
    pb == 32'h0000_0300;
    pb[r][c] == 2'b11;
    iv == 7'h20;
    iv[si] == 1'b1;
  }
endclass

// Positions partly or wholly out of range read 0 there (IEEE 1800-2023 11.5.1)
class Range;
  rand bit [7:0] lo, hi, ng;
  rand bit [2:0] l, h, a, k;
  rand bit signed [2:0] n;
  // verilator lint_off ASCRANGE
  rand bit [0:7] av;
  // verilator lint_on ASCRANGE
  rand bit [8:1] nv;
  rand bit [3:-4] lv;
  rand bit [3:0] q;
  constraint c_range {
    lo == 8'h01;
    lo[l-:2] == 2'b10;
    hi == 8'h80;
    hi[h+:2] == 2'b01;
    ng == 8'hff;
    ng[n] == 1'b0;
    av == 8'h01;
    av[a+:2] == 2'b10;
    nv == 8'h01;
    nv[q] == 1'b1;
    lv == 8'h0f;
    k > 3;
    lv[k] == 1'b0;
  }
endclass

// A position read at the call (IEEE 1800-2023 6.24.1)
class AtCall;
  bit [7:0] v = 8'h40;
  rand bit [2:0] i;
  rand bit b, c;
  constraint c_at_call {
    b == v[const'(i)];
    c == this.v[const'(i)];
  }
endclass

// Vectors the call keeps, and a position that is not random
class Kept;
  bit [7:0] v = 8'h40;
  rand bit [7:0] w = 8'h02, y = 8'h02;
  rand bit [2:0] i, j;
  int s = 6;
  constraint c_kept {
    v[i] == 1'b1;
    w[j] == 1'b1;
    y == v[s] + 8'd1;
  }
endclass

// Positions a call with arguments may leave random without naming them, read at the call: one a
// soft dist names, one a with clause reads, and one whose rand_mode pre_randomize sets
class ArgsDist;
  bit [7:0] v = 8'h40;
  static rand bit [2:0] s;
  rand bit b;
  constraint c_dist {
    b == v[s];
    soft s dist {[0 : 7] := 1};
  }
endclass

class ArgsWith;
  bit [7:0] v = 8'h40;
  static rand bit [2:0] s;
  rand bit b;
  constraint c_with {b == v[s];}
endclass

class ArgsSet;
  bit [7:0] v = 8'h40;
  static rand bit [2:0] s;
  rand bit b;
  constraint c_set {b == v[s];}
  function void pre_randomize();
    s.rand_mode(1);
  endfunction
endclass

// Positions in a family with both rand_mode arrays that a with clause's call solves: one the call
// names, and every one when the call has no arguments (IEEE 1800-2023 18.11)
class ArgsNamed;
  static rand bit [7:0] sv;
  bit [7:0] v = 8'b0110_1100;
  rand bit b;
  rand bit [2:0] k;
endclass

module t;
  initial begin
    automatic Forms f = new;
    automatic Range g = new;
    automatic AtCall a = new;
    automatic string s = "ab";
    automatic Kept k = new;
    automatic ArgsDist ad = new;
    automatic ArgsWith aw = new;
    automatic ArgsSet ar = new;
    automatic ArgsNamed an = new;
    automatic bit [7:0] sv;
    automatic bit [2:0] sb;
    automatic int ok;
    ok = f.randomize();
    `checkd(ok, 1);
    `checkd(f.b, 10);
    `checkd(f.p, 4);
    `checkd(f.m, 5);
    `checkd(Forms::s, 3);
    `checkd(f.e, 2);
    `checkd(f.r, 1);
    `checkd(f.c, 0);
    `checkd(f.si, 5);
    ok = g.randomize();
    `checkd(ok, 1);
    `checkd(g.l, 0);
    `checkd(g.h, 7);
    `checkd(g.n < 0, 1);
    `checkd(g.a, 7);
    `checkd(g.q, 1);
    `checkd(g.k > 3, 1);
    a.i = 6;
    ok = a.randomize();
    `checkd(ok, 1);
    `checkd(a.b, 1'b1);
    `checkd(a.c, 1'b1);
    `checkd(const'(s).len(), 2);
    // An unlisted variable is state (IEEE 1800-2023 18.11)
    ok = k.randomize(i, j);
    `checkd(ok, 1);
    `checkd(k.i, 6);
    `checkd(k.j, 1);
    `checkd(k.w, 8'h02);
    ok = k.randomize() with {
      w == 8'h80;
      w[j] == 1'b1;
    };
    `checkd(ok, 1);
    `checkd(k.j, 7);
    `checkd(k.y, 2);
    ArgsDist::s = 6;
    ok = ad.randomize(b);
    `checkd(ok, 1);
    `checkd(ad.b, 1'b1);
    ArgsWith::s = 6;
    ok = aw.randomize(b) with {s != 3'd0;};
    `checkd(ok, 1);
    `checkd(aw.b, 1'b1);
    ArgsSet::s = 6;
    ok = ar.randomize(b);
    `checkd(ok, 1);
    `checkd(ar.b, 1'b1);
    ArgsNamed::sv.rand_mode(1);
    for (int i = 0; i < 8; ++i) begin
      an.k = 3'(i);
      an.b = 1'b1;
      ok = an.randomize(k) with {b == v[k];};
      `checkd(ok, 1);
      `checkd(an.v[an.k], 1'b1);
      `checkd(an.b, 1'b1);
      an.k = 3'(i);
      ok = an.randomize(an.k) with {b == v[k];};
      `checkd(ok, 1);
      `checkd(an.v[an.k], 1'b1);
      an.k = 3'(i);
      ok = an.randomize() with {
        b == v[k];
        b == 1'b1;
      };
      `checkd(ok, 1);
      `checkd(an.v[an.k], 1'b1);
      an.k = 3'(i);
      ok = an.randomize(b) with {b == v[k];};
      `checkd(ok, 1);
      `checkd(an.k, 3'(i));
      `checkd(an.b, an.v[i]);
    end
    ok = std::randomize(
        sv, sb
    ) with {
      sv == 8'h10;
      sv[sb+:2] == 2'b01;
    };
    `checkd(ok, 1);
    `checkd(sb, 4);
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

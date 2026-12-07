// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

typedef struct {
  rand bit [6:0] f;
  rand bit [4:0] arr[2];
} sf_t;

// Constraints read elements of static rand arrays whose rand_mode is off
class StaticArr;
  static rand bit [6:0] f[3:1];
  static rand bit [4:0] g[2][3];
  static rand sf_t s[1:3];
  rand bit [6:0] x;
  rand bit [6:0] r;
  rand bit [6:0] v;
  rand bit [4:0] u;
  constraint c {
    f[1] != 7'd1;
    g[0][0] != g[0][1];
    x == f[3] + 1;
    r < f[2];
    v == s[2].f;
    u == s[3].arr[1];
  }
endclass

// A dist and a soft constraint read them
class StaticDist;
  static rand bit [6:0] w[2];
  rand bit [6:0] y;
  rand bit [6:0] z;
  constraint c {
    y dist {w[0] := 1, w[1] := 1};
    soft z == w[1];
  }
endclass

// Reads at a solved bit position, invalid indices, an X index and next to a same-named static
// array of a rand member class keep the frozen values, and satisfy the constraints on success
class SelPin;
  static rand bit [6:0] sa[2];
  rand bit [6:0] x;
  rand bit [2:0] k;
  constraint c {x[0] == sa[1][k];}
endclass

// verilator lint_off WIDTHTRUNC
class IdxPin;
  static rand bit [6:0] ia[2];
  rand bit [6:0] x;
  bit [1:0] si = 2;
  constraint c {x == ia[si];}
endclass
// verilator lint_on WIDTHTRUNC

// verilator lint_off SELRANGE
class XPin;
  static rand bit [6:0] xa[3];
  rand bit [6:0] x;
  constraint c {x == xa[2'bx1];}
endclass

class RangePin;
  static rand sf_t ra[3];
  rand bit [6:0] x;
  constraint c {x == ra[3].f;}
endclass

// A read outside a static integral array gives the default value
class OutArr;
  static rand bit [6:0] oa[3];
  rand bit [6:0] x;
  constraint c {x == oa[3];}
endclass
// verilator lint_on SELRANGE

class DupChild;
  static rand bit [6:0] dup[2];
  rand bit [6:0] y;
  constraint c {y == dup[1];}
endclass

class DupParent;
  static rand bit [6:0] dup[2];
  rand DupChild h = new;
  rand bit [6:0] y;
  constraint c {y == dup[0];}
endclass

module t;
  initial begin
    begin
      automatic StaticArr sa = new;
      automatic int ok;
      automatic bit [6:0] prev_r = 0;
      automatic bit r_changed = 0;
      StaticArr::f[1] = 7'd2;
      StaticArr::f[2] = 7'd100;
      StaticArr::f[3] = 7'd40;
      StaticArr::g[0][0] = 5'd3;
      StaticArr::g[0][1] = 5'd4;
      StaticArr::s[2].f = 7'd77;
      StaticArr::s[3].arr[1] = 5'd13;
      StaticArr::f.rand_mode(0);
      StaticArr::g.rand_mode(0);
      StaticArr::s.rand_mode(0);
      repeat (20) begin
        ok = sa.randomize();
        `checkd(ok, 1);
        `checkd(StaticArr::f[1], 2);
        `checkd(StaticArr::f[3], 40);
        `checkd(StaticArr::g[0][1], 4);
        `checkd(sa.x, 41);
        `checkd(sa.r < 100, 1);
        `checkd(StaticArr::s[2].f, 77);
        `checkd(sa.v, 77);
        `checkd(sa.u, 13);
        if (sa.r != prev_r) r_changed = 1;
        prev_r = sa.r;
      end
      `checkd(r_changed, 1);
      StaticArr::g[0][1] = 5'd3;
      ok = sa.randomize();
      `checkd(ok, 0);
      StaticArr::g[0][1] = 5'd4;
      StaticArr::f.rand_mode(1);
      StaticArr::s.rand_mode(1);
      r_changed = 0;
      repeat (20) begin
        ok = sa.randomize();
        `checkd(ok, 1);
        `checkd(StaticArr::f[1] != 1, 1);
        `checkd(sa.x, 7'(StaticArr::f[3] + 1));
        `checkd(sa.r < StaticArr::f[2], 1);
        `checkd(sa.v, StaticArr::s[2].f);
        `checkd(sa.u, StaticArr::s[3].arr[1]);
        if (StaticArr::s[2].f != 77) r_changed = 1;
      end
      `checkd(r_changed, 1);
    end
    begin
      automatic StaticDist sd = new;
      automatic int ok;
      automatic bit [127:0] seen = 0;
      StaticDist::w = '{7'd20, 7'd90};
      StaticDist::w.rand_mode(0);
      repeat (20) begin
        ok = sd.randomize();
        `checkd(ok, 1);
        `checkd(sd.y == 20 || sd.y == 90, 1);
        `checkd(sd.z, 90);
        seen[sd.y] = 1'b1;
      end
      `checkd($countones(seen), 2);
    end
    begin
      automatic SelPin p = new;
      SelPin::sa = '{7'h00, 7'h55};
      SelPin::sa.rand_mode(0);
      repeat (20) begin
        if (p.randomize() == 1) `checkd(p.x[0], SelPin::sa[1][p.k]);
      end
    end
    begin
      automatic IdxPin p = new;
      IdxPin::ia = '{7'd11, 7'd45};
      IdxPin::ia.rand_mode(0);
      if (p.randomize() == 1) `checkd(p.x, 0);
    end
    begin
      automatic XPin p = new;
      XPin::xa = '{7'd11, 7'd45, 7'd99};
      XPin::xa.rand_mode(0);
      if (p.randomize() == 1) `checkd(p.x, 0);
    end
    begin
      automatic RangePin p = new;
      RangePin::ra[0].f = 7'd11;
      RangePin::ra.rand_mode(0);
      if (p.randomize() == 1) `checkd(p.x, 0);
    end
    begin
      automatic OutArr p = new;
      automatic int ok;
      OutArr::oa = '{7'd11, 7'd45, 7'd99};
      OutArr::oa.rand_mode(0);
      ok = p.randomize();
      `checkd(ok, 1);
      `checkd(p.x, 0);
    end
    begin
      automatic DupParent p = new;
      DupParent::dup = '{7'd10, 7'd11};
      DupParent::dup.rand_mode(0);
      repeat (5) begin
        if (p.randomize() == 1) `checkd(p.h.y, DupChild::dup[1]);
        `checkd(DupParent::dup[1], 11);
      end
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

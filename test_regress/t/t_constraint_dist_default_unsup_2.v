// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class CondDist;
  rand bit [3:0] a;
  constraint c_if {if (a[0]) a dist {0 := 1, default :/ 1};}
endclass

class Forms;
  rand CondDist cd;
  rand bit [3:0] c, d, f, g, u, r, t, w;
  rand bit [64:0] wide;
  bit [3:0] lim;
  constraint c_expr {(c dist {0 := 1, default :/ 1}) || d[0];}
  constraint c_op {d + 4'd1 dist {0 := 1, default :/ 1};}
  constraint c_use {
    u dist {0 := 1, default :/ 1};
    u < 3;
  }
  constraint c_range {r dist {[0 : 3] :/ 1, default :/ 1};}
  constraint c_total {t dist {1 := 64'hFFFF_FFFF_FFFF_FFFF, default :/ 2};}
  constraint c_item {f dist {lim := 1, default :/ 1};}
  constraint c_xitem {g dist {4'b10x1 := 1, default :/ 1};}
  constraint c_wide {wide dist {0 := 1, default :/ 1};}
  constraint c_weight {w dist {0 := lim, default :/ 1};}
endclass

class Soft;
  rand bit [3:0] x, y;
  constraint c_x {x dist {0 := 1, default :/ 1};}
  constraint c_y {soft y == 3;}
endclass

module t;
  initial begin
    automatic Forms obj = new;
    int ok;
    ok = obj.randomize();
  end
endmodule

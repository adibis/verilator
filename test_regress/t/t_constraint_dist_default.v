// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// A 'default :/' dist item weights the values no other item lists, each equally
// (IEEE 1800-2023 18.5.3).

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define check_range(gotv,minv,maxv) do if ((gotv) < (minv) || (gotv) > (maxv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d-%0d\n", `__FILE__,`__LINE__, (gotv), (minv), (maxv)); `stop; end while(0);
// verilog_format: on

typedef enum bit [2:0] {
  EA = 0,
  EB = 1,
  EC = 2,
  ED = 5,
  EE = 7
} e_t;

class Dists;
  rand bit [3:0] x;
  rand bit y;
  rand bit [6:0] r;
  rand bit signed [4:0] s;
  rand e_t e;
  rand bit [2:0] o;
  rand bit [3:0] lt;
  rand bit [2:0] a[4];
  constraint c_x {x dist {0 := 1, default :/ 3};}
  constraint c_y {y dist {0 := 1, 1 := 3, default :/ 6};}
  constraint c_r {r dist {[0 : 3] :/ 1, [4 : 7] := 1, 9 := 0, default :/ 2};}
  constraint c_s {s dist {[-4 : -1] :/ 1, default :/ 1};}
  constraint c_e {e dist {EA := 3, default :/ 1};}
  constraint c_o {soft o dist {default :/ 5};}
  constraint c_lt {
    lt dist {0 := 1, default :/ 1};
    lt < 3;
  }
  constraint c_a {foreach (a[i]) a[i] dist {0 :/ 1, default :/ 1};}
endclass

class VarWeight;
  rand bit [3:0] x;
  int unsigned w;
  constraint c {x dist {[1 : 2] :/ 1, default :/ w};}
endclass

module t;
  initial begin
    Dists obj;
    VarWeight vobj;
    int ok;
    int cx[16];
    int cy[2];
    int cr[3];
    int cs[2];
    int ce[e_t];
    int co[8];
    int clt[4];
    int ca;
    int listed;
    obj = new;
    repeat (2000) begin
      ok = obj.randomize();
      `checkd(ok, 1);
      ++cx[obj.x];
      ++cy[obj.y];
      `checkd(obj.r == 9, 0);
      if (obj.r <= 3) ++cr[0];
      else if (obj.r <= 7) ++cr[1];
      else ++cr[2];
      if (obj.s < 0 && obj.s >= -4) ++cs[0];
      else if (obj.s > 0) ++cs[1];
      ++ce[obj.e];
      ++co[obj.o];
      ++clt[obj.lt[1:0]];
      foreach (obj.a[i]) if (obj.a[i] == 0) ++ca;
    end
    // Zero takes a quarter; the 15 other values share the rest equally
    `check_range(cx[0], 400, 600);
    for (int v = 1; v < 16; ++v) `check_range(cx[v], 50, 150);
    // Every value is listed, so the default weight counts for nothing
    `check_range(cy[0], 400, 600);
    // A := range weighs each of its values, a :/ range shares its weight
    `check_range(cr[0], 200, 380);
    `check_range(cr[1], 1000, 1290);
    `check_range(cr[2], 450, 700);
    // Half from -4 to -1; 15 of the 28 other values are positive
    `check_range(cs[0], 880, 1120);
    `check_range(cs[1], 440, 630);
    // The default set is the four other enum values
    `check_range(ce[EA], 1380, 1620);
    `check_range(ce[EB], 70, 180);
    `check_range(ce[EC], 70, 180);
    `check_range(ce[ED], 70, 180);
    `check_range(ce[EE], 70, 180);
    foreach (co[i]) `check_range(co[i], 150, 350);
    // Another constraint leaves 1 and 2 of the default set
    `check_range(clt[0], 880, 1120);
    `check_range(clt[1], 400, 600);
    `check_range(clt[2], 400, 600);
    `check_range(ca, 3600, 4400);
    obj.c_x.constraint_mode(0);
    ok = obj.randomize() with {x == 0;};
    `checkd(ok, 1);
    ok = obj.randomize() with {o == 6;};
    `checkd(ok, 1);
    `checkd(obj.o, 6);

    vobj = new;
    // A zero default weight leaves only the listed values
    repeat (100) begin
      ok = vobj.randomize();
      `checkd(ok, 1);
      `checkd(vobj.x inside {1, 2}, 1);
    end
    vobj.w = 3;
    listed = 0;
    repeat (2000) begin
      ok = vobj.randomize();
      `checkd(ok, 1);
      if (vobj.x inside {1, 2}) ++listed;
    end
    `check_range(listed, 400, 600);
    // A frozen value outside the listed items still satisfies the dist
    vobj.x = 9;
    vobj.x.rand_mode(0);
    ok = vobj.randomize();
    `checkd(ok, 1);
    `checkd(vobj.x, 9);

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

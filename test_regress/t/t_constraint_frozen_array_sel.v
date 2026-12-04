// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define checkh(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got='h%x exp='h%x\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class Table;
  rand bit [6:0] x;
  rand bit [6:0] target[3:1][2];
  rand bit [64:0] wide[0:2][2];
  rand bit [64:0] w;
  rand bit [6:0] cube[2][3][2];
  rand bit [6:0] y;
  rand bit [1:0] idx;
  constraint c_elem {idx inside {[1:3]}; x == target[idx][1];}
  constraint c_wide {w == wide[idx - 1][1];}
  constraint c_cube {y == cube[1][idx - 1][0];}
endclass

typedef struct {
  rand bit [6:0] v[2];
  rand bit [6:0] m[4][2];
} rec_t;

class Rec;
  rand rec_t r[3];
  rand bit [6:0] x;
  rand bit [1:0] ri;
  bit en;
  constraint c_rec {if (en) x == r[ri].v[1];}
  constraint c_member {if (en) x == r[1].m[ri][0];}
endclass

class Sub;
  rand bit [6:0] t[2][3];
endclass

class Outer;
  rand Sub s;
  rand bit [6:0] y;
  rand bit k;
  constraint c_sub {y == s.t[k][2];}
  function new();
    s = new;
  endfunction
endclass

module t;
  initial begin
    begin
      automatic Table tb = new;
      automatic int ok;
      automatic int seen[4] = '{0, 0, 0, 0};
      foreach (tb.target[i, j]) tb.target[i][j] = 7'(i * 16 + j);
      foreach (tb.wide[i, j]) tb.wide[i][j] = {i[0], 64'hfeed_0000_0000_0000 | 64'(i * 2 + j)};
      foreach (tb.cube[i, j, k]) tb.cube[i][j][k] = 7'(i * 32 + j * 4 + k);
      tb.target.rand_mode(0);
      tb.wide.rand_mode(0);
      tb.cube.rand_mode(0);
      repeat (30) begin
        ok = tb.randomize();
        `checkd(ok, 1);
        `checkd(tb.x, 7'(tb.idx * 16 + 1));
        `checkh(tb.w, tb.wide[tb.idx - 1][1]);
        `checkd(tb.y, 7'(32 + (tb.idx - 1) * 4));
        seen[tb.idx] = 1;
      end
      `checkd(seen[1] + seen[2] + seen[3], 3);
      `checkd(tb.target[2][1], 7'h21);
      tb.target.rand_mode(1);
      tb.idx = 2;
      ok = tb.randomize(x, w, y);
      `checkd(ok, 1);
      `checkd(tb.x, 7'h21);
      `checkd(tb.y, 7'h24);
      tb.c_elem.constraint_mode(0);
      tb.c_wide.constraint_mode(0);
      tb.c_cube.constraint_mode(0);
      tb.target.rand_mode(0);
      ok = tb.randomize();
      `checkd(ok, 1);
    end
    begin
      automatic Outer o = new;
      automatic int ok;
      o.s.t[0][2] = 7'h11;
      o.s.t[1][2] = 7'h55;
      o.s.t.rand_mode(0);
      repeat (10) begin
        ok = o.randomize();
        `checkd(ok, 1);
        `checkd(o.y, o.k ? 7'h55 : 7'h11);
      end
    end
    begin
      automatic Rec rc = new;
      automatic int ok;
      ok = rc.randomize(x, ri);
      `checkd(ok, 1);
      rc.r.rand_mode(0);
      ok = rc.randomize();
      `checkd(ok, 1);
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

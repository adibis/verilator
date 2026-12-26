// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class PowUnsigned;
  rand bit [6:0] b, r;
  rand bit [3:0] e;
  constraint c { r == b ** e; }
endclass

class PowSigned;
  rand bit signed [6:0] b, r;
  rand bit signed [3:0] e;
  constraint c { r == b ** e; b inside {[-3:3]}; }
endclass

class PowUnsignedBase;
  rand bit [32:0] b, r;
  rand bit signed [1:0] e;
  constraint c { r == b ** e; b inside {[0:3], 33'h1_ffff_ffff}; }
endclass

class PowConstBase;
  rand bit [8:0] r, s;
  rand bit [2:0] e;
  int n;
  constraint c { r == 9'd3 ** e; s == 9'd3 ** n; }
endclass

class PowSolve;
  rand bit [7:0] b;
  rand bit [3:0] e;
  constraint c { b ** e == 8'd81; b > 1; e > 1; }
endclass

class PowConstWide;
  rand int x;
  rand int y;
  rand int z;
  rand int v;
  rand int w;
  rand int unsigned n;
  rand int unsigned r;
  constraint c {
    x inside {[-40 : 40]};
    y == (-1) ** x;
    z == (-3) ** x;
    v == 1 ** x;
    w == 0 ** x;
    r == 3 ** n;
  }
endclass

class PowNested;
  rand bit [3:0] e, r;
  constraint c { r == e ** (e ** (e ** (e ** (e ** (e ** e))))); }
endclass

module t;
  initial begin
    begin
      automatic PowUnsigned pu = new;
      automatic int seen[int];
      automatic int ok;
      repeat (40) begin
        ok = pu.randomize();
        `checkd(ok, 1);
        `checkd(pu.r, pu.b ** pu.e);
        seen[int'(pu.e)] = 1;
      end
      if (seen.size() < 6) `stop;
      pu.e = 4'd3;
      pu.e.rand_mode(0);
      ok = pu.randomize() with { b == 7'd5; };
      `checkd(ok, 1);
      `checkd(pu.r, 7'd125);
      pu.e.rand_mode(1);
      ok = pu.randomize() with { b == 7'd0; e == 4'd0; };
      `checkd(ok, 1);
      `checkd(pu.r, 7'd1);
    end
    begin
      automatic PowSigned ps = new;
      automatic int negs = 0;
      automatic int ok;
      repeat (40) begin
        ok = ps.randomize();
        `checkd(ok, 1);
        `checkd(ps.r, ps.b ** ps.e);
        if (ps.e < 0) ++negs;
      end
      if (negs == 0) `stop;
      ok = ps.randomize() with { b == -7'sd1; e == -4'sd3; };
      `checkd(ok, 1);
      `checkd(ps.r, -7'sd1);
      ok = ps.randomize() with { b == -7'sd1; e == -4'sd2; };
      `checkd(ok, 1);
      `checkd(ps.r, 7'sd1);
      ok = ps.randomize() with { b == 7'sd0; e == -4'sd1; };
      `checkd(ok, 1);
      `checkd(ps.r, 7'sd0);
      ok = ps.randomize() with { b == 7'sd2; e == -4'sd1; };
      `checkd(ok, 1);
      `checkd(ps.r, 7'sd0);
    end
    begin
      automatic PowUnsignedBase pb = new;
      automatic int ok;
      repeat (20) begin
        ok = pb.randomize();
        `checkd(ok, 1);
        `checkd(pb.r, pb.b ** pb.e);
      end
      ok = pb.randomize() with { b == 33'h1_ffff_ffff; e == -2'sd1; };
      `checkd(ok, 1);
      `checkd(pb.r, 33'd0);
    end
    begin
      automatic PowConstBase pc = new;
      automatic int ok;
      repeat (10) begin
        pc.n = $urandom_range(5);
        ok = pc.randomize();
        `checkd(ok, 1);
        `checkd(pc.r, 9'd3 ** pc.e);
        `checkd(pc.s, 9'd3 ** pc.n);
      end
    end
    begin
      automatic PowSolve sv = new;
      automatic int seen[int];
      automatic int ok;
      repeat (20) begin
        ok = sv.randomize();
        `checkd(ok, 1);
        `checkd(8'(sv.b ** sv.e), 8'd81);
        seen[int'(sv.e)] = 1;
      end
      if (seen.size() < 2) `stop;
      ok = sv.randomize() with { b == 8'd3; e == 4'd3; };
      `checkd(ok, 0);
    end
    begin
      automatic PowNested pn = new;
      automatic int seen[int];
      automatic int ok;
      repeat (20) begin
        ok = pn.randomize();
        `checkd(ok, 1);
        `checkd(pn.r, pn.e ** (pn.e ** (pn.e ** (pn.e ** (pn.e ** (pn.e ** pn.e))))));
        seen[int'(pn.e)] = 1;
      end
      if (seen.size() < 4) `stop;
    end
    begin
      automatic PowConstWide pw = new;
      automatic int negs = 0;
      automatic int ok;
      repeat (40) begin
        ok = pw.randomize();
        `checkd(ok, 1);
        `checkd(pw.y, (-1) ** pw.x);
        `checkd(pw.z, (-3) ** pw.x);
        `checkd(pw.v, 1);
        `checkd(pw.w, 0 ** pw.x);
        `checkd(pw.r, 3 ** pw.n);
        if (pw.x < 0) negs++;
      end
      if (negs == 0) `stop;
      // Negative exponents (IEEE 1800-2023 Table 11-4)
      ok = pw.randomize() with {x == -3;};
      `checkd(ok, 1);
      `checkd(pw.y, -1);
      `checkd(pw.z, 0);
      `checkd(pw.w, 0);
      ok = pw.randomize() with {x == -2;};
      `checkd(ok, 1);
      `checkd(pw.y, 1);
      ok = pw.randomize() with {
        x == 3;
        n == 20;
      };
      `checkd(ok, 1);
      `checkd(pw.z, -27);
      `checkd(pw.r, 32'd3486784401);
      ok = pw.randomize() with {z == 81;};
      `checkd(ok, 1);
      `checkd(pw.x, 4);
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

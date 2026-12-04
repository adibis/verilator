// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// Bit and part selects whose base depends on a random variable use the solved base.

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0)
// verilog_format: on

class BitSel;
  rand bit [3:0] i;
  rand bit [14:0] p;
  bit [14:0] pv;
  constraint c {
    p == pv;
    p[i] == 1;
  }
endclass

class PartSel;
  rand bit [2:0] j;
  rand bit [16:0] q;
  constraint c {
    j < 7;
    q[j * 2 +: 2] == 2'd3;
    q[j * 2 + 2 +: 2] == 2'd2;
  }
endclass

class Dormant;
  rand bit [3:0] i;
  rand bit [15:0] p;
  bit en;
  constraint c_off {
    p[i] == 1;
    p == 0;
  }
  constraint c_guard {
    if (en) {
      p[i * 2 +: 2] == 2'd3;
      p == 0;
    }
  }
endclass

class Frozen;
  rand bit [3:0] i;
  rand bit [15:0] p;
  constraint c {p[i +: 3] == 3'b110;}
endclass

class Inline;
  rand bit [3:0] i;
  rand bit [15:0] p;
endclass

class IntBase;
  rand bit [15:0] p1;
  rand bit [15:0] p2;
  rand bit [15:0] p3;
  rand bit [94:0] w;
  rand int i;
  rand int unsigned u;
  rand byte b;
  rand longint l;
  constraint c {
    p1 == 16'h0100;
    p1[i] == 1;
    p2 == 16'h8100;
    p2[u +: 3] == 3'b001;
    p3 == 16'h0001;
    p3[int'(b) +: 2] == 2'b10;
    w == 95'h1 << 70;
    // verilator lint_off WIDTHTRUNC
    w[l] == 1;
    // verilator lint_on WIDTHTRUNC
  }
endclass

class NoAlias;
  rand bit [15:0] p;
  rand int unsigned k;
  constraint c {
    p == 16'h0001;
    p[k +: 3] == 3'b100;
  }
endclass

module t;
  initial begin
    begin
      BitSel o;
      int r;
      o = new;
      for (int b = 0; b < 15; b += 3) begin
        o.pv = 15'(1) << b;
        r = o.randomize();
        `checkd(r, 1);
        `checkd(int'(o.i), b);
      end
    end

    begin
      PartSel o;
      int r;
      int seen;
      o = new;
      seen = 0;
      repeat (20) begin
        r = o.randomize();
        `checkd(r, 1);
        `checkd(o.q[o.j*2+:2], 2'd3);
        `checkd(o.q[o.j*2+2+:2], 2'd2);
        seen |= 1 << o.j;
      end
      if ($countones(seen) < 2) `stop;
    end

    // Bases outside the vector read 0 instead of wrapping into it
    begin
      IntBase o;
      int r;
      o = new;
      repeat (20) begin
        r = o.randomize();
        `checkd(r, 1);
        `checkd(o.i, 8);
        if (o.u != 8 && o.u != 15) `stop;
        `checkd(o.b, -1);
        `checkd(o.l, 70);
      end
    end

    begin
      NoAlias o;
      int r;
      o = new;
      r = o.randomize();
      `checkd(r, 0);
    end

    // Disabled or falsely guarded constraints stay inactive
    begin
      Dormant o;
      int r;
      o = new;
      o.c_off.constraint_mode(0);
      o.en = 0;
      repeat (5) begin
        r = o.randomize();
        `checkd(r, 1);
      end
    end

    begin
      Frozen o;
      int r;
      o = new;
      o.i = 5;
      o.i.rand_mode(0);
      repeat (5) begin
        r = o.randomize();
        `checkd(r, 1);
        `checkd(o.i, 5);
        `checkd(o.p[7:5], 3'b110);
      end
    end

    begin
      Inline o;
      bit [3:0] idx;
      bit [15:0] pv;
      int r;
      o = new;
      r = o.randomize() with {
        p == 16'h0040;
        p[i] == 1;
      };
      `checkd(r, 1);
      `checkd(o.i, 6);
      pv = 16'h0400;
      r = std::randomize(idx) with {pv[idx] == 1;};
      `checkd(r, 1);
      `checkd(idx, 10);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

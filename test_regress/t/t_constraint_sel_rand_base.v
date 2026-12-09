// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// Selects whose position the solver decides
class BitSel;
  rand bit [14:0] v;
  rand bit [3:0] b;
  rand bit [7:0] w;
  rand bit [2:0] c;
  constraint c_one {
    v == 15'h0400;
    v[b] == 1'b1;
  }
  constraint c_any {
    w == 8'h5a;
    w[c] == 1'b1;
  }
endclass

class PartSel;
  rand bit [30:0] p;
  rand bit [4:0] i;
  constraint c {
    p == 31'h0000_0f00;
    p[i+:4] == 4'hf;
  }
endclass

class WideSel;
  rand bit [69:0] w;
  rand bit [6:0] b;
  rand bit [6:0] x;
  rand bit [2:0] p;
  rand bit [7:0] y;
  rand bit [2:0] n;
  constraint c {
    w == 70'h1 << 66;
    b < 7'd70;
    w[b] == 1'b1;
    x == 7'h7f;
    x[p] == 1'b0;
    y == 8'h40;
    n < 3'd3;
    y[n+3'd4] == 1'b1;
  }
endclass

class ElemSel;
  rand bit [7:0] v;
  rand bit [2:0] p[2];
  constraint c {
    v == 8'h24;
    v[p[0]] == 1'b1;
    p.sum() with (int'(v[item])) == 2;
    p[0] < p[1];
  }
endclass

class FreeSel;
  rand bit [7:0] v;
  rand bit [2:0] b;
  constraint c {v[b] == 1'b1;}
endclass

// Positions made with shifts, extensions and constant selects of random variables
class ExprSel;
  rand bit [15:0] w;
  rand bit [3:0] s;
  rand bit [1:0] e;
  rand bit [7:0] c;
  constraint c_w {
    w == 16'h0120;
    s < 4'd8;
    w[s << 1] == 1'b1;
    w[4'(e) + 4'd3] == 1'b1;
    w[c[3:0]] == 1'b1;
    c[7:4] == 4'd0;
    c[3:0] != 4'd8;
  }
endclass

// Positions the solver keeps on the value from before the call
class StaleSel;
  rand bit [7:0] v;
  rand bit [2:0] d[];
  static rand bit [2:0] sa[2];
  rand bit [2:0] b;
  constraint c {
    v == 8'hff;
    v[d[0]] == 1'b1;
    v[sa[0]] == 1'b1;
    v[b - 3'd1] == 1'b1;
  }
  function new();
    d = new[1];
  endfunction
endclass

// Positions that some calls solve: variables with rand_mode or out of an argument list
class CallSel;
  rand bit [2:0] b;
  rand bit [7:0] v;
  constraint c {
    b inside {3'd4, 3'd5};
    v[b] == 1'b1;
    v[0] == 1'b0;
    v == (8'h1 << b);
  }
endclass

// A position that is not rand, made random by the argument list (IEEE 1800-2023 18.11)
class ArgSel;
  bit [2:0] p;
  rand bit [7:0] v;
  constraint c {
    p inside {3'd2, 3'd6};
    v[p] == 1'b1;
    v == (8'h1 << p);
  }
endclass

// The select is in the with clause of randomize()
class InlineSel;
  rand bit [7:0] v;
  rand bit [2:0] b;
endclass

// A disable soft of another variable leaves the soft select in force
class SoftSel;
  rand bit [6:0] v;
  rand bit [2:0] i;
  rand bit lshr;
  constraint c {
    i == 1;
    v inside {0, 2};
    soft v[i] == 1'b1;
    disable soft lshr;
  }
endclass

// Selects outside the change, in a block that is off
class OffSel;
  rand bit [7:0] v;
  rand bit [15:0] h;
  // verilator lint_off ASCRANGE
  rand bit [0:7] av;
  // verilator lint_on ASCRANGE
  rand bit [8:1] nv;
  rand bit [2:0] b, p[2], q[2], pp[2][2], d[];
  rand bit [3:0] m;
  rand bit e;
  randc bit [2:0] rc;
  randc bit [3:0] rc4;
  rand bit signed [2:0] sg;
  static rand bit [2:0] sp;
  constraint off {
    v[m[2:0]] == 1'b1;
    v[3'(b * 4)] == 1'b1;
    v[sg] == 1'b1;
    v[rc + b] == 1'b1;
    v[b * rc] == 1'b1;
    v[b << m] == 1'b1;
    v[rc >> 1] == 1'b1;
    h[4'(rc)] == 1'b1;
    v[h[4'(rc)+:3]] == 1'b1;
    v[p[e]] == 1'b1;
    v[p[e+1'b1]] == 1'b1;
    v[pp[0][1]] == 1'b1;
    v[q[0]] == 1'b1;
    av[b] == 1'b1;
    nv[4'(b)] == 1'b1;
    d.size() == 1;
    v[b] == 1'b1;
    v[sp] == 1'b1;
    v[rc4[2:0]] == 1'b1;
    foreach (p[i]) v[p[i]] == 1'b1;
    p.sum() with (int'(v[q[item.index]])) > 0;
  }
endclass

module t;
  initial begin
    automatic BitSel bs = new;
    automatic PartSel ps = new;
    automatic WideSel ws = new;
    automatic ElemSel es = new;
    automatic FreeSel fs = new;
    automatic int ok;
    automatic bit [7:0] seen = 0;
    for (int cyc = 0; cyc < 20; ++cyc) begin
      bs.b = 4'(cyc);
      ps.i = 5'(cyc);
      ws.b = 7'(cyc);
      ws.p = 3'(cyc);
      ws.n = 3'(cyc);
      es.p[0] = 3'(cyc);
      ok = bs.randomize();
      `checkd(ok, 1);
      `checkd(bs.b, 10);
      `checkd(bs.w[bs.c], 1'b1);
      seen[bs.c] = 1'b1;
      ok = ps.randomize();
      `checkd(ok, 1);
      `checkd(ps.i, 8);
      ok = ws.randomize();
      `checkd(ok, 1);
      `checkd(ws.b, 66);
      `checkd(ws.p, 7);
      `checkd(ws.n, 2);
      ok = es.randomize();
      `checkd(ok, 1);
      `checkd(es.p[0], 2);
      `checkd(es.p[1], 5);
      // A frozen vector keeps its value, the position is solved
      fs.v = 8'b0000_1000;
      fs.v.rand_mode(0);
      fs.b = 3'(cyc);
      ok = fs.randomize();
      `checkd(ok, 1);
      `checkd(fs.b, 3);
      fs.v.rand_mode(1);
      fs.b = 3'(cyc);
      ok = fs.randomize() with {v == 8'h40;};
      `checkd(ok, 1);
      `checkd(fs.b, 6);
    end
    `checkd(seen, 8'h5a);
    ok = fs.randomize() with {v == 8'h00;};
    `checkd(ok, 0);

    begin
      automatic CallSel cs = new;
      repeat (10) begin
        cs.b.rand_mode(1);
        cs.b = 0;
        ok = cs.randomize();
        `checkd(ok, 1);
        `checkd(cs.v, 8'h1 << cs.b);
        cs.b.rand_mode(0);
        cs.b = 3'd5;
        ok = cs.randomize();
        `checkd(ok, 1);
        `checkd(cs.v, 8'h20);
        cs.b.rand_mode(1);
        cs.b = 0;
        cs.v = 8'h10;
        ok = cs.randomize(b);
        `checkd(ok, 1);
        `checkd(cs.b, 4);
        `checkd(cs.v, 8'h10);
        cs.b = 3'd5;
        ok = cs.randomize(v);
        `checkd(ok, 1);
        `checkd(cs.v, 8'h20);
      end
    end
    begin
      automatic ArgSel as = new;
      repeat (10) begin
        as.p = 0;
        ok = as.randomize(p, v);
        `checkd(ok, 1);
        `checkd(as.v, 8'h1 << as.p);
      end
    end
    begin
      automatic ExprSel xs = new;
      automatic StaleSel st = new;
      repeat (10) begin
        xs.s = 0;
        xs.e = 0;
        xs.c = 0;
        ok = xs.randomize();
        `checkd(ok, 1);
        `checkd(xs.s, 4);
        `checkd(xs.e, 2);
        `checkd(xs.c, 5);
        ok = st.randomize();
        `checkd(ok, 1);
        `checkd(st.v, 8'hff);
      end
    end

    begin
      automatic InlineSel is = new;
      automatic bit [7:0] sv;
      automatic bit [2:0] sb;
      repeat (10) begin
        is.b = 0;
        ok = is.randomize() with {
          v == 8'h20;
          v[b] == 1'b1;
        };
        `checkd(ok, 1);
        `checkd(is.b, 5);
        sb = 0;
        ok = std::randomize(sv, sb) with {
          sv == 8'h10;
          sv[sb+:2] == 2'b01;
        };
        `checkd(ok, 1);
        `checkd(sb, 4);
      end
    end

    begin
      automatic OffSel os = new;
      os.m.rand_mode(1);
      os.q.rand_mode(1);
      os.off.constraint_mode(0);
      ok = os.randomize();
      `checkd(ok, 1);
    end

    begin
      automatic SoftSel ss = new;
      ss.i = 1;
      repeat (10) begin
        ok = ss.randomize();
        `checkd(ok, 1);
        `checkd(ss.v, 2);
      end
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// A random index outside a random array's range reads the default value 0 (IEEE 1800-2023 7.4.6)

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class IntIndex;
  rand bit [3:0] d[4];
  rand int i;
  constraint c {
    foreach (d[k]) d[k] != 0;
    d[i] == 0;
  }
endclass

class PinnedIndex;
  rand bit [3:0] d[4];
  rand int i;
  constraint c {
    foreach (d[k]) d[k] == 4'(k + 1);
    i == 5;
    d[i] == d[1];
  }
endclass

class PartialArray;
  rand bit [3:0] d[5];
  rand bit [2:0] u;
  constraint c {
    foreach (d[k]) d[k] == 4'd9;
    d[u] == 4'd5;
  }
endclass

class SignedWideIndex;
  rand bit [6:0] d[8];
  rand bit signed [3:0] s;
  rand bit [64:0] w;
  // verilator lint_off WIDTHTRUNC
  constraint c {
    foreach (d[k]) d[k] != 0;
    d[s] == 0;
    d[w] == 0;
  }
  // verilator lint_on WIDTHTRUNC
endclass

class RangeIndex;
  rand bit [3:0] desc[5:2];
  // verilator lint_off ASCRANGE
  rand bit [3:0] asc[2:5];
  // verilator lint_on ASCRANGE
  rand bit [3:0] neg[1:-2];
  rand int k;
  rand int j;
  rand int n;
  constraint c {
    foreach (desc[x]) desc[x] != 0;
    foreach (asc[x]) asc[x] != 0;
    foreach (neg[x]) neg[x] != 0;
    desc[k] == 0;
    asc[j] == 0;
    neg[n] == 0;
  }
endclass

class InlineIndex;
  rand bit [3:0] d[4];
  rand int i;
  constraint c { foreach (d[k]) d[k] != 0; }
endclass

// Constraints that never hold while off or guarded off
typedef struct {rand bit [3:0] f;} Elem;

class DormantIndex;
  rand bit [3:0] d[4];
  rand bit [3:0] d5[5];
  rand bit [3:0] r[5:2];
  rand Elem e[4];
  rand byte sb;
  rand bit [3:0] one[5:5];
  rand bit [3:0] neg[-1:-1];
  bit [3:0] t[4];
  rand int i;
  rand bit [7:0] v;
  rand bit [2:0] b;
  bit en;
  constraint c_pin { foreach (d[k]) d[k] == 4'(k + 1); }
  constraint c_off {
    i == 6;
    d[i] == d[2];
    one[i +: 1] == 4'd1;
    neg[i +: 1] == 4'd1;
    t[i] == 4'd1;
    d[i] == 4'(v[b]);
    d5[v[2:0]] == 4'd1;
    r[sb] == 4'd1;
    one[i - 3 +: 1] == 4'd1;
    one[i >> 1 +: 1] == 4'd1;
    e[i].f == 4'd1;
  }
  constraint c_guard { if (en) { i == 7; d[i] == 4'd3; } }
endclass

class Holder;
  rand int i;
endclass

// Narrow, scaled, offset and part-selected indices within the range
class ValidRebasedIndex;
  rand bit [1:0] n;
  rand bit [3:0] e[6];
  rand int i;
  rand bit [7:0] u;
  rand bit [3:0] a[9:5];
  rand bit [3:0] b[5:9];
  // verilator lint_off WIDTHEXPAND
  constraint c {
    foreach (e[k]) e[k] == 4'(k + 1);
    foreach (a[k]) a[k] == 4'(k);
    foreach (b[k]) b[k] == 4'(k);
    i inside {[3:4]};
    u inside {[5:9]};
    e[n] == 4'd3;
    a[i * 2] == 4'd8;
    b[i + 3] == 4'd7;
    a[u[3:0]] == 4'(u);
  }
  // verilator lint_on WIDTHEXPAND
endclass

// Invalid signed, member and negative-range indices read 0
class InvalidRebasedIndex;
  rand bit signed [1:0] s;
  rand bit [3:0] w[5];
  rand Holder h;
  rand bit [3:0] g[-2:1];
  rand int j;
  rand bit [3:0] q[9:5];
  // verilator lint_off WIDTHEXPAND
  constraint c {
    foreach (w[k]) w[k] != 0;
    foreach (g[k]) g[k] != 0;
    foreach (q[k]) q[k] != 0;
    w[s] == 0;
    q[h.i] == 0;
    g[j] == 0;
  }
  // verilator lint_on WIDTHEXPAND
  function new();
    h = new;
  endfunction
endclass

// Valid indices into a range below 0
class NegativeRangeIndex;
  rand bit [3:0] g[-2:1];
  rand int j;
  constraint c {
    foreach (g[k]) g[k] == 4'(k + 3);
    j inside {[-2:1]};
    g[j] != 4'd1;
  }
endclass

// Valid indices in soft, dist, four-state and two-dimensional reads
class MasterPathIndex;
  rand bit [3:0] d[4];
  rand logic [3:0] l[4];
  rand bit [3:0] m[3][4];
  rand int i;
  rand int j;
  rand int k;
  rand int n;
  constraint c {
    foreach (d[x]) d[x] == 4'(x + 1);
    i inside {[0:3]};
    j inside {[0:3]};
    k inside {[0:2]};
    n inside {[0:3]};
    soft d[i] == 4'd3;
    d[j] dist { 4'd2 := 1, 4'd4 := 1 };
    l[n] == 4'd5;
    m[k][1] == 4'd7;
  }
endclass

module t;
  initial begin
    static NegativeRangeIndex obj = new;
    int ok;
    int seen[int];
    repeat (20) begin
      ok = obj.randomize();
      `checkd(ok, 1);
      `checkd(obj.j >= -1 && obj.j <= 1, 1);
      `checkd(obj.g[obj.j], 4'(obj.j + 3));
      seen[obj.j] = 1;
    end
    `checkd(seen.num() > 1, 1);
  end

  initial begin
    static ValidRebasedIndex obj = new;
    int ok;
    repeat (10) begin
      ok = obj.randomize();
      `checkd(ok, 1);
      `checkd(obj.n, 2);
      `checkd(obj.i, 4);
      `checkd(obj.a[obj.u[3:0]], obj.u[3:0]);
    end
  end

  initial begin
    static InvalidRebasedIndex obj = new;
    int ok;
    repeat (10) begin
      ok = obj.randomize();
      `checkd(ok, 1);
      `checkd(obj.s < 0, 1);
      `checkd(obj.h.i < 5 || obj.h.i > 9, 1);
      `checkd(obj.j < -2 || obj.j > 1, 1);
    end
  end

  initial begin
    static MasterPathIndex obj = new;
    int ok;
    int seen[int];
    repeat (20) begin
      ok = obj.randomize();
      `checkd(ok, 1);
      `checkd(obj.i, 2);
      `checkd(obj.d[obj.j] == 4'd2 || obj.d[obj.j] == 4'd4, 1);
      `checkd(obj.l[obj.n], 4'd5);
      `checkd(obj.m[obj.k][1], 4'd7);
      seen[obj.j] = 1;
    end
    `checkd(seen.num(), 2);
  end

  initial begin
    begin
      IntIndex o;
      int ok;
      int seen[int];
      o = new;
      repeat (20) begin
        ok = o.randomize();
        `checkd(ok, 1);
        `checkd(o.i < 0 || o.i > 3, 1);
        seen[o.i] = 1;
      end
      `checkd(seen.num() > 1, 1);
    end

    begin
      PinnedIndex o;
      int ok;
      o = new;
      ok = o.randomize();
      `checkd(ok, 0);
    end

    begin
      PartialArray o;
      int ok;
      o = new;
      ok = o.randomize();
      `checkd(ok, 0);
    end

    begin
      SignedWideIndex o;
      int ok;
      int seen[int];
      o = new;
      repeat (20) begin
        ok = o.randomize();
        `checkd(ok, 1);
        `checkd(o.s < 0, 1);
        `checkd(o.w > 7, 1);
        seen[int'(o.s)] = 1;
      end
      `checkd(seen.num() > 1, 1);
    end

    begin
      RangeIndex o;
      int ok;
      o = new;
      repeat (20) begin
        ok = o.randomize();
        `checkd(ok, 1);
        `checkd(o.k < 2 || o.k > 5, 1);
        `checkd(o.j < 2 || o.j > 5, 1);
        `checkd(o.n < -2 || o.n > 1, 1);
      end
    end

    begin
      InlineIndex o;
      int ok;
      o = new;
      repeat (10) begin
        ok = o.randomize() with { d[i] == 0; };
        `checkd(ok, 1);
        `checkd(o.i < 0 || o.i > 3, 1);
      end
      ok = o.randomize() with { i == 9; d[i] != 0; };
      `checkd(ok, 0);
    end

    begin
      bit [3:0] d[4];
      int i;
      int ok;
      repeat (10) begin
        ok = std::randomize(d, i) with { foreach (d[k]) d[k] != 0; d[i] == 0; };
        `checkd(ok, 1);
        `checkd(i < 0 || i > 3, 1);
      end
    end

    begin
      DormantIndex o;
      int ok;
      o = new;
      o.c_off.constraint_mode(0);
      o.en = 0;
      repeat (5) begin
        ok = o.randomize();
        `checkd(ok, 1);
        `checkd(o.d[3], 4);
      end
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

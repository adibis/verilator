// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

// Test soft constraint solving per IEEE 1800-2023 18.5.13

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define check_range(gotv,minv,maxv) do if ((gotv) < (minv) || (gotv) > (maxv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d-%0d\n", `__FILE__,`__LINE__, (gotv), (minv), (maxv)); `stop; end while(0);
// verilog_format: on

// Case 1: Only soft, no hard -- soft should be satisfied
class Case1;
  rand int x;
  constraint c_soft {soft x == 5;}
endclass

// Case 2: Two soft on same var -- last-wins (c_b declared after c_a)
class Case2;
  rand int x;
  constraint c_a {soft x == 5;}
  constraint c_b {soft x == 10;}
endclass

// Case 3: Soft on different vars -- both should be satisfied
class Case3;
  rand int x;
  rand int y;
  constraint c_x {soft x == 7;}
  constraint c_y {soft y == 3;}
endclass

// Case 4: Soft range partially covered by hard -- SAT at intersection
class Case4;
  rand int x;
  constraint c_soft {soft x inside {[1 : 10]};}
  constraint c_hard {x inside {[5 : 15]};}
endclass

// Case 5: Soft completely overridden by hard -- hard wins
class Case5;
  rand int x;
  constraint c_soft {soft x == 5;}
  constraint c_hard {x > 10;}
endclass

typedef struct {rand bit [6:0] f;} case6_st;
class Case6Inner;
  rand bit [6:0] z;
endclass
class Case6Base;
  rand bit [6:0] q = 7'd5, w;
  constraint c_base {soft q == 7'd5 && w == 7'd9;}
endclass
class Case6 extends Case6Base;
  rand bit [6:0] num, den, aa, a, x, f, q, samples[];
  rand case6_st s;
  rand Case6Inner other;
  function new;
    other = new;
    super.q.rand_mode(0);
  endfunction
  constraint c_kept {
    den == 7'd3;
    soft num / den == 7'd3;
    soft aa == 7'd9;
    soft s.f == 7'd5;
    disable soft x;
    disable soft f;
    disable soft q;
  }
  constraint c_dropped {
    samples.size() inside {[1 : 3]};
    soft a == 7'd5;
    soft other.z == 7'd5;
    soft samples.size() == 2;
    disable soft a;
    disable soft other;
    disable soft samples;
  }
endclass

class Case7;
  rand bit [6:0] data, x;
  rand bit [2:0] idx;
  constraint c_bit {idx == 3'd5; soft data == 7'h20; soft data[idx] == 1'b1; disable soft x;}
endclass
class Case8;
  rand bit [3:0] t, w, u;
  rand bit [7:0] pt, pw, pn;
  constraint c_tw {t == 4'd15; w == 4'd15; u == 4'd15;}
  constraint c_dist {
    soft pt dist {8'd104 := t, 8'd9 := 1};
    soft pw dist {8'd104 := w, 8'd9 := 1};
    soft pn dist {8'd104 := u, 8'd9 := 1};
    disable soft t;
    disable soft w;
  }
endclass

class Case9;
  rand bit [6:0] sel, x, r, v, arr[], odd[];
  rand bit [1:0] di;
  constraint c_dyn {
    arr.size() == 4;
    foreach (arr[i]) arr[i] == 7'(i + 10);
    di == 2'd2;
    soft r == 7'd12;
    soft r == arr[di];
    disable soft sel;
  }
  constraint c_empty {odd.size() == 0; soft v == 7'd9; soft odd.sum() == 7'd0; disable soft x;}
endclass

// Soft compares with a whole state array next to a disabled variable
class Case10;
  rand bit [3:0] f[4], b;
  bit [3:0] g[4] = '{4'd1, 4'd0, 4'd1, 4'd1};
  constraint c_s {soft f == g; soft b == 4'd3; soft b inside {g};}
  constraint c_h {foreach (f[i]) f[i] inside {[0 : 1]};}
endclass

// A preference on the size of an array, disabled by a subclass
class Case11Base;
  rand bit [6:0] samples[];
  rand bit [6:0] score;
  constraint prefs {soft score == 7'd7; soft samples.size() == 2 && score == 7'd9;}
endclass
class Case11 extends Case11Base;
  constraint d {disable soft super.samples;}
endclass

// Soft reads through a random index next to a disabled variable
class Case13;
  rand bit [6:0] x, y, z, w, v, r[4];
  bit [6:0] s[4] = '{7'd1, 7'd2, 7'd3, 7'd4};
  rand bit [1:0] idx;
  constraint c_s {soft y == s[idx]; soft z == r[idx]; soft w == s[1];}
  constraint c_h {idx == 2'd2;}
  constraint c_f {if (idx == 2'd2) soft v == 7'd5;}
endclass

// Soft compares of two rand arrays next to a disabled variable stay when they can only need to
// hold, but not next to compares that can also need to fail
class Case12;
  rand bit [3:0] p[2], q[2], b, y;
  constraint c_s {soft p == q; soft (p == q) && (y == 4'd2);}
endclass
class Case12Text extends Case12;
  rand bit [3:0] m[2][2], n[2][2];
  rand bit c;
  constraint c_t {
    soft (p == q) || c;
    soft c ? (p == q) : (y == 4'd1);
    soft m[0] == n[0];
    soft (p == q) ? (y == 4'd2) : (y == 4'd3);
    soft (p == q) != 1'b0;
  }
endclass

// Soft reads of a rand sub-object's members next to disabled variables of similar names, and
// a member disabled through another handle to its object
class Case14Inner;
  rand bit [6:0] bb, b, cc[3], dd[3], hz;
  rand bit [1:0] i;
  rand Case6Inner lf = new;
  constraint c_i {i < 3;}
endclass
class Case14;
  rand Case14Inner h, g, ha[2];
  rand bit [6:0] b, bb, z;
  function new;
    h = new;
    g = h;
    foreach (ha[k]) ha[k] = new;
  endfunction
  constraint c_s {
    soft h.bb == 7'd5;
    soft h.cc[h.i] == 7'd6;
    soft h.cc == h.dd;
    soft h.b == 7'd7;
    soft h.lf.z == 7'd4;
    soft ha[1].hz == 7'd8;
    disable soft b;
    disable soft bb;
    disable soft z;
    disable soft g.b;
    disable soft ha[1].hz;
  }
endclass

module t;
  initial begin
    automatic Case14 c14 = new;
    int ok;
    int b_seen[int], hz_seen[int];
    repeat (20) begin
      ok = c14.randomize();
      `checkd(ok, 1)
      `checkd(c14.h.bb, 7'd5)
      `checkd(c14.h.cc[c14.h.i], 7'd6)
      `checkd(c14.h.cc == c14.h.dd, 1)
      `checkd(c14.h.lf.z, 7'd4)
      b_seen[int'(c14.h.b)] = 1;
      hz_seen[int'(c14.ha[1].hz)] = 1;
    end
    if (b_seen.num() < 2 || hz_seen.num() < 2) `stop;
  end

  initial begin
    automatic Case7 c7 = new;
    automatic Case8 c8 = new;
    automatic Case9 c9 = new;
    automatic Case10 c10 = new;
    automatic Case11 c11 = new;
    automatic Case12 c12 = new;
    automatic Case12Text c12t = new;
    int y_seen[int];
    automatic Case13 c13 = new;
    automatic int nt = 0, nw = 0, nu = 0;
    int ok;
    c11.samples = new[2];
    c13.r.rand_mode(0);
    c8.t = 15;
    c8.w = 15;
    c8.u = 15;
    repeat (200) begin
      ok = c8.randomize();
      `checkd(ok, 1)
      if (c8.pt == 104) ++nt;
      if (c8.pw == 104) ++nw;
      if (c8.pn == 104) ++nu;
    end
    if (nt > 150 || nw > 150 || nu < 150) `stop;
    repeat (20) begin
      ok = c7.randomize();
      `checkd(ok, 1)
      `checkd(c7.data, 7'h20)
      ok = c9.randomize();
      `checkd(ok, 1)
      `checkd(c9.r, 7'd12)
      `checkd(c9.v, 7'd9)
      ok = c10.randomize() with {disable soft b; b == 4'd9;};
      `checkd(ok, 1)
      `checkd(c10.b, 4'd9)
      ok = c11.randomize() with {this.samples.size() inside {[1 : 3]};};
      `checkd(ok, 1)
      `checkd(c11.score, 7'd7)
      ok = c12.randomize() with {disable soft b;};
      `checkd(ok, 1)
      `checkd(c12.p == c12.q, 1)
      `checkd(c12.y, 4'd2)
      ok = c12t.randomize() with {disable soft b;};
      `checkd(ok, 1)
      y_seen[int'(c12t.y)] = 1;
      ok = c13.randomize() with {disable soft x; x == 7'd9;};
      `checkd(ok, 1)
      `checkd(c13.w, 7'd2)
      `checkd(c13.v, 7'd5)
    end
    if (y_seen.num() < 2) `stop;
  end

  initial begin
    automatic Case6 c6 = new;
    int ok;
    int a_seen[int], z_seen[int];
    repeat (40) begin
      ok = c6.randomize();
      `checkd(ok, 1)
      `checkd(c6.num / c6.den, 3)
      `checkd(c6.aa, 9)
      `checkd(c6.s.f, 5)
      `checkd(c6.w, 9)
      a_seen[int'(c6.a)] = 1;
      z_seen[int'(c6.other.z)] = 1;
      ok = c6.randomize() with {samples.size() == 2;};
      `checkd(ok, 1)
      `checkd(c6.samples.size(), 2)
      `checkd(c6.aa, 9)
    end
    if (a_seen.num() < 2 || z_seen.num() < 2) `stop;
  end

  // disable soft on variables randomized by std::randomize()
  initial begin
    bit [3:0] x, y;
    int ok;
    repeat (10) begin
      ok = std::randomize(x, y) with {soft x == 4'd5; soft y == 4'd6; disable soft x; x != 4'd5;};
      `checkd(ok, 1)
      `checkd(y, 4'd6)
    end
  end

  Case1 c1;
  Case2 c2;
  Case3 c3;
  Case4 c4;
  Case5 c5;
  int rand_ok;

  initial begin
    c1 = new;
    c2 = new;
    c3 = new;
    c4 = new;
    c5 = new;

    repeat (20) begin
      // Case 1: only soft, no hard -- soft satisfied
      rand_ok = c1.randomize();
      `checkd(rand_ok, 1)
      `checkd(c1.x, 5)

      // Case 2: two soft on same var -- last-wins
      rand_ok = c2.randomize();
      `checkd(rand_ok, 1)
      `checkd(c2.x, 10)

      // Case 3: soft on different vars -- both satisfied
      rand_ok = c3.randomize();
      `checkd(rand_ok, 1)
      `checkd(c3.x, 7)
      `checkd(c3.y, 3)

      // Case 4: soft range partially covered by hard -- intersection [5:10]
      rand_ok = c4.randomize();
      `checkd(rand_ok, 1)
      `check_range(c4.x, 5, 10)

      // Case 5: soft completely overridden by hard -- hard wins
      rand_ok = c5.randomize();
      `checkd(rand_ok, 1)
      if (c5.x <= 10) begin
        $write("%%Error: %s:%0d: x=%0d should be > 10\n", `__FILE__, `__LINE__, c5.x);
        `stop;
      end
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

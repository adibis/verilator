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

class Case9;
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

module t;
  initial begin
    Case7 c7;
    Case8 c8;
    Case9 c9;
    int ok;
    int nt, nw, nu;
    c7 = new;
    c8 = new;
    c9 = new;
    c9.t = 15;
    c9.w = 15;
    c9.u = 15;
    nt = 0;
    nw = 0;
    nu = 0;
    repeat (200) begin
      ok = c9.randomize();
      `checkd(ok, 1)
      if (c9.pt == 104) ++nt;
      if (c9.pw == 104) ++nw;
      if (c9.pn == 104) ++nu;
    end
    if (nt > 150 || nw > 150 || nu < 150) `stop;
    repeat (20) begin
      ok = c7.randomize();
      `checkd(ok, 1)
      `checkd(c7.data, 7'h20)
      ok = c8.randomize();
      `checkd(ok, 1)
      `checkd(c8.r, 7'd12)
      `checkd(c8.v, 7'd9)
    end
  end

  initial begin
    Case6 c6;
    int ok;
    int a_seen[int];
    int z_seen[int];
    int size_seen[int];
    c6 = new;
    repeat (40) begin
      ok = c6.randomize();
      `checkd(ok, 1)
      `checkd(c6.num / c6.den, 3)
      `checkd(c6.aa, 9)
      `checkd(c6.s.f, 5)
      `checkd(c6.w, 9)
      a_seen[int'(c6.a)] = 1;
      z_seen[int'(c6.other.z)] = 1;
      size_seen[c6.samples.size()] = 1;
    end
    if (a_seen.num() < 2 || z_seen.num() < 2 || size_seen.num() < 2) `stop;
  end

  // disable soft on variables randomized by std::randomize()
  initial begin
    bit [3:0] x;
    bit [3:0] y;
    int ok;
    repeat (10) begin
      ok = std::randomize(x, y) with {
        soft x == 4'd5;
        soft y == 4'd6;
        disable soft x;
        x != 4'd5;
      };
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

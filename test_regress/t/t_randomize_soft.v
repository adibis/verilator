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

// Case: Soft under a constraint if conflicting with hard -- dropped, for random and state
// guards, in an implication, a then and an else branch, and nested
class SoftIfConflict;
  rand bit [3:0] x;
  rand bit [3:0] y;
  bit [3:0] s;
  constraint c_rand {if (y > 4'd7) soft x == 4'd5;}
  constraint c_state {if (s > 4'd7) soft x == 4'd4;}
  constraint c_impl {(y > 4'd7) -> soft x == 4'd3;}
  constraint c_else {
    if (s < 4'd7) {
      x == 4'd1;
    } else {
      soft x == 4'd2;
    }
  }
  constraint c_nested {if (s > 4'd7) if (y > 4'd7) soft x == 4'd8;}
  constraint c_wide {if (y > 4'd7) soft x & 4'd1;}
  constraint c_x {x == 4'd6;}
  constraint c_y {y == 4'd9;}
endclass

// Case: Soft under a constraint if without conflict -- applies only while the guard holds
class SoftIfHolds;
  rand bit [3:0] x;
  rand bit [3:0] z;
  rand bit [3:0] w;
  rand bit [3:0] y;
  rand bit [3:0] v;
  rand bit [3:0] u;
  bit g;
  function bit on();
    return g;
  endfunction
  constraint c_soft {if (g) soft x == 4'd5;}
  constraint c_call {if (on()) soft w == 4'd4;}
  constraint c_dist {
    if (g) {
      soft z dist {4'd2 := 1};
    }
  }
  constraint c_else {
    if (y < 4'd8) {
      soft v == 4'd2;
    } else {
      soft v == 4'd3;
    }
  }
  constraint c_wide {if (z == 4'd2) soft u & 4'd4;}
endclass

// Case: Soft under a constraint if keeps its place among softs -- the later soft wins
class SoftIfOrder;
  rand bit [3:0] x;
  rand bit [3:0] y;
  rand bit [3:0] z;
  bit g = 1'b1;
  constraint c_a {
    if (g) {
      soft x == 4'd5;
      soft x == 4'd9;
      soft y == 4'd8;
    }
    soft y == 4'd3;
  }
  constraint c_base {soft z == 4'd7;}
  constraint c_override {
    if (g) {
      disable soft z;
      soft z == 4'd3;
    }
  }
endclass

// Case: Hard and soft under one guard -- the hard one still holds
class SoftIfMixed;
  rand bit [3:0] x;
  bit g = 1'b1;
  constraint c_mixed {
    if (g) {
      x inside {[4'd1 : 4'd9]};
      soft x == 4'd12;
    }
  }
endclass

// Case: Soft under a constraint if in a foreach -- each element's soft is dropped alone
class SoftIfForeach;
  rand bit [3:0] a[3];
  constraint c_soft {foreach (a[i]) if (i != 1) soft a[i] == 4'd5;}
  constraint c_hard {a[0] == 4'd6;}
endclass

// Case: Soft under a constraint if in randomize() with, on a class with a sized queue
class SoftIfWith;
  rand bit [3:0] x;
  rand bit [3:0] y;
  rand bit [3:0] q[$];
  constraint c_size {q.size() == 2;}
endclass

// Case: Soft under a null check of a handle -- the handle is read only when not null
class SoftIfNullItem;
  bit [3:0] v = 4'd7;
endclass

class SoftIfNull;
  rand bit [3:0] x;
  SoftIfNullItem h;
  constraint c_soft {if (h != null) soft x == h.v;}
endclass

module t;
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

    begin
      automatic SoftIfConflict c = new;
      c.s = 4'd9;
      rand_ok = c.randomize();
      `checkd(rand_ok, 1)
      `checkd(c.x, 6)
    end

    begin
      automatic SoftIfHolds c = new;
      automatic int not5 = 0;
      c.g = 1'b1;
      repeat (10) begin
        rand_ok = c.randomize();
        `checkd(rand_ok, 1)
        `checkd(c.x, 5)
        `checkd(c.z, 2)
        `checkd(c.w, 4)
        `checkd(c.v, (c.y < 4'd8) ? 2 : 3)
        `checkd(c.u & 4'd4, 4)
      end
      c.g = 1'b0;
      repeat (20) begin
        rand_ok = c.randomize();
        `checkd(rand_ok, 1)
        if (c.x != 5) not5++;
      end
      `check_range(not5, 1, 20)
    end

    begin
      automatic SoftIfOrder c = new;
      rand_ok = c.randomize();
      `checkd(rand_ok, 1)
      `checkd(c.x, 9)
      `checkd(c.y, 3)
      `checkd(c.z, 3)
    end

    begin
      automatic SoftIfMixed c = new;
      repeat (10) begin
        rand_ok = c.randomize();
        `checkd(rand_ok, 1)
        `check_range(c.x, 1, 9)
      end
    end

    begin
      automatic SoftIfForeach c = new;
      rand_ok = c.randomize();
      `checkd(rand_ok, 1)
      `checkd(c.a[0], 6)
      `checkd(c.a[2], 5)
    end

    begin
      automatic SoftIfWith c = new;
      automatic bit [3:0] a;
      automatic bit [3:0] b;
      automatic bit g = 1'b1;
      rand_ok = c.randomize() with {
        if (y > 4'd7) soft x == 4'd5;
        x == 4'd6;
        y == 4'd9;
      };
      `checkd(rand_ok, 1)
      `checkd(c.x, 6)
      `checkd(c.q.size(), 2)
      rand_ok = c.randomize() with {
        if (g) soft x == 4'd5;
        x == 4'd7;
      };
      `checkd(rand_ok, 1)
      `checkd(c.x, 7)
      rand_ok = std::randomize(
          a, b
      ) with {
        if (b > 4'd7) soft a == 4'd5;
        a == 4'd6;
        b == 4'd9;
      };
      `checkd(rand_ok, 1)
      `checkd(a, 6)
    end

    begin
      automatic SoftIfNull c = new;
      rand_ok = c.randomize();
      `checkd(rand_ok, 1)
      c.h = new;
      rand_ok = c.randomize();
      `checkd(rand_ok, 1)
      `checkd(c.x, 7)
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

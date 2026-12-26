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

// Soft dists contradicted by hard constraints are discarded, also under implications
class SoftDist;
  rand bit [7:0] x;
  rand bit [7:0] y;
  rand bit [7:0] z;
  rand bit a;
  rand bit b;
  constraint c_hard {
    a == 1'b1;
    b == 1'b1;
    x == 8'd5;
    y == 8'd5;
    z == 8'd5;
  }
  constraint c_soft {
    soft x dist {
      8'd7 := 1,
      8'd8 := 15
    };
    soft a -> y dist {
      8'd7 := 1,
      8'd8 := 15
    };
    soft a -> b -> z dist {
      8'd7 := 1,
      8'd8 := 15
    };
  }
endclass

// A soft dist whose weighted choice is contradicted still keeps its value set
class SoftDistPick;
  rand bit [7:0] x;
  rand bit a;
  constraint c_hard {
    a == 1'b1;
    x != 8'd8;
  }
  constraint c_soft {
    soft a -> x dist {
      8'd7 := 1,
      8'd8 := 15
    };
  }
endclass

// A soft dist under a false implication leaves its variable free
class SoftDistOff;
  rand bit [7:0] x;
  rand bit a;
  constraint c_hard {a == 1'b0;}
  constraint c_soft {
    soft a -> x dist {
      8'd7 := 1,
      8'd8 := 15
    };
  }
endclass

// Soft dists under an implication in a foreach are discarded element by element
class SoftDistForeach;
  rand bit [7:0] arr[3];
  rand bit en;
  constraint c_hard {
    en == 1'b1;
    foreach (arr[i]) arr[i] == 8'd5;
  }
  constraint c_soft {
    foreach (arr[i])
    soft en -> arr[i] dist {
      8'd10 := 1,
      8'd20 := 1
    };
  }
endclass

// A satisfiable soft dist under an implication on a variable with rand_mode holds
class SoftDistMode;
  rand bit [7:0] x;
  rand bit en;
  constraint c_hard {en == 1'b1;}
  constraint c_soft {
    soft en -> x dist {
      8'd10 := 1,
      8'd20 := 1
    };
  }
endclass

module t;
  Case1 c1;
  Case2 c2;
  Case3 c3;
  Case4 c4;
  Case5 c5;
  SoftDist sd;
  SoftDistPick sdp;
  SoftDistOff sdo;
  SoftDistForeach sdf;
  SoftDistMode sdm;
  int rand_ok;
  int free_x;

  initial begin
    c1 = new;
    c2 = new;
    c3 = new;
    c4 = new;
    c5 = new;
    sd = new;
    sdp = new;
    sdo = new;
    sdf = new;
    sdm = new;
    sdm.x.rand_mode(1);
    free_x = 0;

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

      // Soft dists contradicted by hard constraints -- hard wins
      rand_ok = sd.randomize();
      `checkd(rand_ok, 1)
      `checkd(sd.x, 5)
      `checkd(sd.y, 5)
      `checkd(sd.z, 5)

      // Soft dist whose weighted choice is contradicted -- its other value
      rand_ok = sdp.randomize();
      `checkd(rand_ok, 1)
      `checkd(sdp.x, 7)

      // Soft dist under a false implication -- x free
      rand_ok = sdo.randomize();
      `checkd(rand_ok, 1)
      if (sdo.x != 7 && sdo.x != 8) free_x++;

      // Soft dists in a foreach contradicted by hard constraints -- hard wins
      rand_ok = sdf.randomize();
      `checkd(rand_ok, 1)
      foreach (sdf.arr[i]) `checkd(sdf.arr[i], 5)

      // Satisfiable soft dist on a variable with rand_mode -- satisfied
      rand_ok = sdm.randomize();
      `checkd(rand_ok, 1)
      `checkd(sdm.x == 10 || sdm.x == 20, 1'b1)
    end
    // x leaves the soft dist under a false implication in some call
    `checkd(free_x != 0, 1'b1)

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

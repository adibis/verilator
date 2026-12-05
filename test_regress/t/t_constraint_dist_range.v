// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Antmicro
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define check_range(gotv,minv,maxv) do if ((gotv) < (minv) || (gotv) > (maxv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d-%0d\n", `__FILE__,`__LINE__, (gotv), (minv), (maxv)); `stop; end while(0);
`define check_tol(gotv,expv) `check_range((gotv), (expv)*(100-TOL_PCT)/100, (expv)*(100+TOL_PCT)/100)
// verilog_format: on

// Scalar: uniform over [0:9] (10% each)
class DistScalarRange;
  rand bit [3:0] x;
  constraint c {
    x dist {
      [4'd0 : 4'd9] := 1
    };
  }
endclass

// Array foreach: uniform over [0:4] (20% each per element)
class DistForeachUniform;
  rand bit [2:0] a[5];
  constraint c {
    foreach (a[i])
    a[i] dist {[3'd0 : 3'd4] := 1};
  }
endclass

// Array foreach: mixed single + range
//   a[i] dist {0 := 5, [1:9] := 1}  total weight = 5+9 = 14
//   0: 5/14 ~= 35.7%,  1..9: 1/14 ~= 7.1% each
class DistForeachMixed;
  rand bit [3:0] a[5];
  constraint c {
    foreach (a[i])
    a[i] dist {
      4'd0 := 5,
      [4'd1 : 4'd9] := 1
    };
  }
endclass

// Scalar signed int: uniform over negative range [-9:0] (10% each)
class DistNegRange;
  rand int x;
  constraint c {
    x dist {
      [-9 : 0] := 1
    };
  }
endclass

// Non-constant unsigned range bounds: uniform over [lo_val:hi_val] = [2:7] (6 values)
class DistVarRangeUnsigned;
  rand bit [3:0] x;
  bit [3:0] lo_val = 4'd2, hi_val = 4'd7;
  constraint c {
    x dist {
      [lo_val : hi_val] := 1
    };
  }
endclass

// Mixed const/non-const bounds: lo is constant, hi is a variable [1:hi_val] = [1:7]
class DistMixedBounds;
  rand bit [3:0] x;
  bit [3:0] hi_val = 4'd7;
  constraint c {
    x dist {
      [4'd1 : hi_val] := 1
    };
  }
endclass

// Signed range crossing zero: -1, 0, 1 and 5 each 1/4
class DistCrossZero;
  rand int x;
  constraint c {
    x dist {
      [-1 : 1] := 1,
      5 := 1
    };
  }
endclass

// Literal 7-bit signed bounds crossing zero: -3..2 each 1/8, 50 is 1/4
class DistCrossZeroLiteral;
  rand bit signed [6:0] x;
  constraint c {
    x dist {
      [7'sh7d : 7'sd2] := 1,
      7'sd50 := 2
    };
  }
endclass

// Non-constant 33-bit signed bounds crossing zero: -2..1 and 5 each 1/5
class DistCrossZeroVar;
  rand bit signed [32:0] x;
  bit signed [32:0] lo_val = -2, hi_val = 1;
  constraint c {
    x dist {
      [lo_val : hi_val] := 1,
      5 := 1
    };
  }
endclass

// ':/' on literal signed bounds crossing zero: -2..2 each 1/10, 9 is 1/2
class DistCrossZeroDiv;
  rand int x;
  constraint c {
    x dist {
      [32'shffff_fffe : 32'sd2] :/ 5,
      9 := 5
    };
  }
endclass

// Full 64-bit signed range: every value equally likely, so half are negative
class DistFull64;
  rand longint x;
  constraint c {
    x dist {
      [64'sh8000_0000_0000_0000 : 64'sh7fff_ffff_ffff_ffff] := 1
    };
  }
endclass

// Full 64-bit unsigned range by state-variable bounds with ':/': the range is 1/2, 5 is 1/2
class DistFull64Var;
  rand bit [63:0] x;
  bit [63:0] lo_val = 0, hi_val = '1;
  constraint c {
    x dist {
      [lo_val : hi_val] :/ 1,
      64'd5 := 1
    };
  }
endclass

// Empty ranges (low bound above high bound) are never drawn: 5 is 1/4, 7 is 3/4
class DistEmptyRange;
  rand int x;
  int lo_val = 1, hi_val = -1;
  constraint c {
    x dist {
      [1 : -1] := 1,
      [lo_val : hi_val] := 1,
      [3 : 1] :/ 4,
      [lo_val : hi_val] :/ 4,
      5 := 1,
      7 := 3
    };
  }
endclass

// Range bounds solved together with the dist: the range is 1/2, 100 is 1/2
class DistRandBounds;
  rand bit [6:0] x, y, z;
  constraint c_swap {y > z;}
  constraint c {
    y < z;
    z < 50;
    x dist {
      [y : z] :/ 1,
      7'd100 := 1
    };
  }
endclass

module t;
  parameter int N = 2000;  // randomize() calls per test
  parameter int TOL_PCT = 30;  // +-% tolerance on expected counts

  initial begin
    int randomize_result;

    // --- T1: scalar uniform [0:9] ---
    // 10 values, expected N/10 each
    begin
      automatic DistScalarRange obj = new();
      int cnt[10];
      foreach (cnt[v]) cnt[v] = 0;
      repeat (N) begin
        randomize_result = obj.randomize();
        `checkd(randomize_result, 1);
        if (obj.x > 4'd9) begin
          $write("%%Error: x=%0d outside valid range [0:9]\n", obj.x);
          `stop;
        end
        cnt[obj.x]++;
      end
      foreach (cnt[v]) `check_tol(cnt[v], N / 10)
    end

    // --- T2: array foreach uniform [0:4], 5 elements * N calls ---
    // total element samples = N*5; 5 values -> expected N each
    begin
      automatic DistForeachUniform obj = new();
      int cnt[5];
      foreach (cnt[v]) cnt[v] = 0;
      repeat (N) begin
        randomize_result = obj.randomize();
        `checkd(randomize_result, 1);
        foreach (obj.a[i]) begin
          if (obj.a[i] > 3'd4) begin
            $write("%%Error: a[%0d]=%0d outside valid range [0:4]\n", i, obj.a[i]);
            `stop;
          end
          cnt[obj.a[i]]++;
        end
      end
      foreach (cnt[v]) `check_tol(cnt[v], N)
    end

    // --- T3: array foreach mixed {0:=5, [1:9]:=1}, 5 elements * N calls ---
    // total element samples = N*5; total weight = 5+9 = 14
    // v=0:    expected N*5*5/14
    // v=1..9: expected N*5*1/14
    begin
      automatic DistForeachMixed obj = new();
      int cnt[10];
      foreach (cnt[v]) cnt[v] = 0;
      repeat (N) begin
        randomize_result = obj.randomize();
        `checkd(randomize_result, 1);
        foreach (obj.a[i]) begin
          if (obj.a[i] > 4'd9) begin
            $write("%%Error: a[%0d]=%0d outside valid range [0:9]\n", i, obj.a[i]);
            `stop;
          end
          cnt[obj.a[i]]++;
        end
      end
      `check_tol(cnt[0], N * 5 * 5 / 14)
      for (int v = 1; v <= 9; v++) `check_tol(cnt[v], N * 5 * 1 / 14)
    end

    // --- T4: signed int, uniform over negative range [-9:0] ---
    // 10 values, expected N/10 each
    // cnt[v] = count of (x == v-9), so v=0 -> x=-9, v=9 -> x=0
    begin
      automatic DistNegRange obj = new();
      int cnt[10];
      foreach (cnt[v]) cnt[v] = 0;
      repeat (N) begin
        randomize_result = obj.randomize();
        `checkd(randomize_result, 1);
        if (obj.x < -9 || obj.x > 0) begin
          $write("%%Error: x=%0d outside valid range [-9:0]\n", obj.x);
          `stop;
        end
        cnt[obj.x+9]++;
      end
      foreach (cnt[v]) `check_tol(cnt[v], N / 10)
    end

    // --- T5: non-constant unsigned range bounds [lo_val:hi_val] = [2:7] ---
    // 6 values, expected N/6 each
    begin
      automatic DistVarRangeUnsigned obj = new();
      int cnt[16];
      foreach (cnt[v]) cnt[v] = 0;
      repeat (N) begin
        randomize_result = obj.randomize();
        `checkd(randomize_result, 1);
        if (obj.x < 4'd2 || obj.x > 4'd7) begin
          $write("%%Error: x=%0d outside valid range [2:7]\n", obj.x);
          `stop;
        end
        cnt[obj.x]++;
      end
      for (int v = 2; v <= 7; v++) `check_tol(cnt[v], N / 6)
    end

    // --- T6: mixed const/non-const bounds [4'd1:hi_val] = [1:7] ---
    // 7 values, expected N/7 each
    begin
      automatic DistMixedBounds obj = new();
      int cnt[16];
      foreach (cnt[v]) cnt[v] = 0;
      repeat (N) begin
        randomize_result = obj.randomize();
        `checkd(randomize_result, 1);
        if (obj.x < 4'd1 || obj.x > 4'd7) begin
          $write("%%Error: x=%0d outside valid range [1:7]\n", obj.x);
          `stop;
        end
        cnt[obj.x]++;
      end
      for (int v = 1; v <= 7; v++) `check_tol(cnt[v], N / 7)
    end

    begin
      automatic DistCrossZero obj = new();
      int cnt[int];
      repeat (N) begin
        randomize_result = obj.randomize();
        `checkd(randomize_result, 1);
        if ((obj.x < -1 || obj.x > 1) && obj.x != 5) begin
          $write("%%Error: x=%0d outside valid set\n", obj.x);
          `stop;
        end
        cnt[obj.x]++;
      end
      for (int v = -1; v <= 1; v++) `check_tol(cnt[v], N / 4)
      `check_tol(cnt[5], N / 4)
    end

    begin
      automatic DistCrossZeroLiteral obj = new();
      int cnt[int];
      repeat (N) begin
        randomize_result = obj.randomize();
        `checkd(randomize_result, 1);
        if ((obj.x < -3 || obj.x > 2) && obj.x != 50) begin
          $write("%%Error: x=%0d outside valid set\n", obj.x);
          `stop;
        end
        cnt[int'(obj.x)]++;
      end
      for (int v = -3; v <= 2; v++) `check_tol(cnt[v], N / 8)
      `check_tol(cnt[50], N / 4)
    end

    begin
      automatic DistCrossZeroVar obj = new();
      int cnt[int];
      repeat (N) begin
        randomize_result = obj.randomize();
        `checkd(randomize_result, 1);
        if ((obj.x < -2 || obj.x > 1) && obj.x != 5) begin
          $write("%%Error: x=%0d outside valid set\n", obj.x);
          `stop;
        end
        cnt[int'(obj.x)]++;
      end
      for (int v = -2; v <= 1; v++) `check_tol(cnt[v], N / 5)
      `check_tol(cnt[5], N / 5)
    end

    begin
      automatic DistCrossZeroDiv obj = new();
      int cnt[int];
      repeat (N) begin
        randomize_result = obj.randomize();
        `checkd(randomize_result, 1);
        if ((obj.x < -2 || obj.x > 2) && obj.x != 9) begin
          $write("%%Error: x=%0d outside valid set\n", obj.x);
          `stop;
        end
        cnt[obj.x]++;
      end
      for (int v = -2; v <= 2; v++) `check_tol(cnt[v], N / 10)
      `check_tol(cnt[9], N / 2)
    end

    begin
      automatic DistFull64 obj = new();
      int negative;
      negative = 0;
      repeat (N) begin
        randomize_result = obj.randomize();
        `checkd(randomize_result, 1);
        if (obj.x < 0) negative++;
      end
      `check_tol(negative, N / 2)
    end

    begin
      automatic DistFull64Var obj = new();
      int five;
      int high;
      five = 0;
      high = 0;
      repeat (N) begin
        randomize_result = obj.randomize();
        `checkd(randomize_result, 1);
        if (obj.x == 5) five++;
        else if (obj.x[63]) high++;
      end
      `check_tol(five, N / 2)
      `check_tol(high, N / 4)
    end

    begin
      automatic DistEmptyRange obj = new();
      int cnt[int];
      repeat (N) begin
        randomize_result = obj.randomize();
        `checkd(randomize_result, 1);
        if (obj.x != 5 && obj.x != 7) begin
          $write("%%Error: x=%0d outside valid set\n", obj.x);
          `stop;
        end
        cnt[obj.x]++;
      end
      `check_tol(cnt[5], N / 4)
      `check_tol(cnt[7], N * 3 / 4)
    end

    begin
      automatic DistRandBounds obj = new();
      int in_range;
      in_range = 0;
      repeat (N / 2) begin
        obj.c_swap.constraint_mode(1);
        obj.c.constraint_mode(0);
        randomize_result = obj.randomize();
        `checkd(randomize_result, 1);
        obj.c_swap.constraint_mode(0);
        obj.c.constraint_mode(1);
        randomize_result = obj.randomize();
        `checkd(randomize_result, 1);
        if (obj.x != 100) begin
          if (obj.x < obj.y || obj.x > obj.z) begin
            $write("%%Error: x=%0d outside [%0d:%0d]\n", obj.x, obj.y, obj.z);
            `stop;
          end
          in_range++;
        end
      end
      `check_tol(in_range, N / 4)
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

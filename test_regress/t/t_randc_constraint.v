// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

// Test: randc variables with additional constraints limiting values
// IEEE 1800-2023 18.4.2: randc cyclic behavior over constrained domain

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define check_range(gotv,minv,maxv) do if ((gotv) < (minv) || (gotv) > (maxv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d-%0d\n", `__FILE__,`__LINE__, (gotv), (minv), (maxv)); `stop; end while(0);
// verilog_format: on

class RandcRange;
  randc bit [3:0] value;  // 4-bit: unconstrained domain = 0-15

  constraint c_range {
    value >= 3;
    value <= 10;
  }

  function void test_cyclic;
    automatic int count[16];
    automatic int domain_size = 8;  // values 3..10
    automatic int randomize_result;
    $display("Test randc with range constraint [3:10]");
    // Run 3 full cycles
    for (int trial = 0; trial < 3; ++trial) begin
      for (int i = 0; i < domain_size; ++i) begin
        randomize_result = randomize();
        `checkd(randomize_result, 1);
        `check_range(value, 3, 10);
        ++count[value];
      end
    end
    // After 3 full cycles, each value in [3,10] should appear exactly 3 times
    for (int v = 3; v <= 10; ++v) begin
      `checkd(count[v], 3);
    end
    // Values outside [3,10] should never appear
    for (int v = 0; v < 3; ++v) begin
      `checkd(count[v], 0);
    end
    for (int v = 11; v < 16; ++v) begin
      `checkd(count[v], 0);
    end
  endfunction
endclass

class RandcSmall;
  randc bit [1:0] val;  // 4 possible values: 0,1,2,3
  constraint c_exclude {val != 0;}  // 3 valid values: 1,2,3

  function void test_cyclic;
    automatic int count[4];
    automatic int domain_size = 3;
    automatic int randomize_result;
    $display("Test randc with exclude constraint (val != 0)");
    // Run 4 full cycles
    for (int trial = 0; trial < 4; ++trial) begin
      for (int i = 0; i < domain_size; ++i) begin
        randomize_result = randomize();
        `checkd(randomize_result, 1);
        `checkd(val == 0, 0);
        ++count[val];
      end
    end
    // After 4 full cycles, each of 1,2,3 should appear exactly 4 times
    `checkd(count[0], 0);
    for (int v = 1; v <= 3; ++v) begin
      `checkd(count[v], 4);
    end
  endfunction
endclass

// Test: Inheritance - parent randc with constraint, child inherits
class RandcParent;
  randc bit [2:0] code;  // 8 values: 0-7
  constraint c_positive {code > 0;}  // 7 valid values: 1-7

  function void test_cyclic;
    automatic int count[8];
    automatic int domain_size = 7;
    automatic int randomize_result;
    $display("Test randc parent with constraint (code > 0)");
    for (int trial = 0; trial < 3; ++trial) begin
      for (int i = 0; i < domain_size; ++i) begin
        randomize_result = randomize();
        `checkd(randomize_result, 1);
        `checkd(code == 0, 0);
        ++count[code];
      end
    end
    for (int v = 1; v <= 7; ++v) begin
      `checkd(count[v], 3);
    end
    `checkd(count[0], 0);
  endfunction
endclass

class RandcChild extends RandcParent;
  // Inherits randc code and c_positive constraint
  constraint c_upper {code <= 5;}  // Further restrict: 1-5 (5 values)

  function void test_cyclic;
    automatic int count[8];
    automatic int domain_size = 5;
    automatic int randomize_result;
    $display("Test randc child with inherited + additional constraint (1 <= code <= 5)");
    for (int trial = 0; trial < 4; ++trial) begin
      for (int i = 0; i < domain_size; ++i) begin
        randomize_result = randomize();
        `checkd(randomize_result, 1);
        `check_range(code, 1, 5);
        ++count[code];
      end
    end
    for (int v = 1; v <= 5; ++v) begin
      `checkd(count[v], 4);
    end
    for (int v = 6; v <= 7; ++v) begin
      `checkd(count[v], 0);
    end
  endfunction
endclass

// Test: constraint_mode() interaction
// Verifies randc cyclic behavior adapts when constraints are toggled at runtime.
// Note: randc cycles are continuous, not per-phase, so we verify constraint
// enforcement and that all valid values eventually appear rather than exact counts.
class RandcModeSwitch;
  randc bit [1:0] x;  // 4 values: 0-3
  constraint c_nonzero {x != 0;}  // 3 valid values: 1,2,3

  function void test_mode_switch;
    automatic int randomize_result;
    automatic bit seen_zero;

    // Phase 1: constraint ON -> x should never be 0, and all of {1,2,3} should appear
    $display("Test constraint_mode: phase 1 (constraint ON)");
    begin
      automatic bit seen[4] = '{0, 0, 0, 0};
      // Run 2 full cycles (6 calls) to ensure all constrained values appear
      for (int i = 0; i < 6; ++i) begin
        randomize_result = randomize();
        `checkd(randomize_result, 1);
        `checkd(x == 0, 0);
        seen[x] = 1;
      end
      for (int v = 1; v <= 3; ++v) begin
        `checkd(seen[v], 1);
      end
    end

    // Phase 2: constraint OFF -> x=0 should eventually appear
    $display("Test constraint_mode: phase 2 (constraint OFF)");
    c_nonzero.constraint_mode(0);
    seen_zero = 0;
    // Run enough calls (2 full cycles of 4 + margin) to see all values
    for (int i = 0; i < 12; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      if (x == 0) seen_zero = 1;
    end
    `checkd(seen_zero, 1);

    // Phase 3: constraint back ON -> x should never be 0 again
    $display("Test constraint_mode: phase 3 (constraint ON again)");
    c_nonzero.constraint_mode(1);
    for (int i = 0; i < 9; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(x == 0, 0);
    end
  endfunction
endclass

// Test: Enum randc with constraint excluding some values
// Use a 2-bit enum where all bit values are valid enum members,
// so the solver domain matches the enum domain exactly.
class RandcEnumConstrained;
  typedef enum bit [1:0] {
    RED = 0,
    GREEN = 1,
    BLUE = 2,
    WHITE = 3
  } color_t;

  randc color_t color;
  constraint c_no_white {color != WHITE;}  // 3 valid: RED, GREEN, BLUE

  function void test_cyclic;
    automatic int count[4] = '{0, 0, 0, 0};
    automatic int domain_size = 3;
    automatic int randomize_result;
    $display("Test randc enum with constraint (exclude WHITE)");
    for (int trial = 0; trial < 4; ++trial) begin
      for (int i = 0; i < domain_size; ++i) begin
        randomize_result = randomize();
        `checkd(randomize_result, 1);
        `checkd(color == WHITE, 0);
        ++count[color];
      end
    end
    for (int v = 0; v <= 2; ++v) begin
      `checkd(count[v], 4);
    end
    `checkd(count[3], 0);
  endfunction
endclass

// Test: Deep cyclic - full 4-bit range 0:15 (16 values, no constraint)
class RandcDeep;
  randc bit [3:0] val;

  function void test_cyclic;
    automatic int count[16];
    automatic int domain_size = 16;
    automatic int randomize_result;
    $display("Test randc deep cyclic [0:15] (16 values)");
    // Run 3 full cycles
    for (int trial = 0; trial < 3; ++trial) begin
      for (int i = 0; i < domain_size; ++i) begin
        randomize_result = randomize();
        `checkd(randomize_result, 1);
        ++count[val];
      end
    end
    // Each value 0..15 should appear exactly 3 times
    for (int v = 0; v < 16; ++v) begin
      `checkd(count[v], 3);
    end
  endfunction
endclass

// Checks that the values a randc variable takes form cycles: no value twice in a cycle, and
// each cycle ending when every legal value is taken
class CycleCheck;
  int legal;  // Number of legal values
  bit seen[int];  // Values of the cycle so far
  int cycles;  // Complete cycles

  function new(int legal);
    this.legal = legal;
  endfunction

  // Starts a new cycle with this many legal values, as when the constraints change
  function void restart(int legal);
    this.legal = legal;
    seen.delete();
  endfunction

  function void add(int value);
    `checkd(seen.exists(value), 0);
    seen[value] = 1;
    if (seen.num() == legal) begin
      seen.delete();
      ++cycles;
    end
  endfunction
endclass

// Test: randc jointly constrained with a rand variable
class RandcJoint;
  randc bit [3:0] x;
  rand bit [3:0] y;
  constraint c_sum {
    x + y == 15;
    y < 12;
  }

  function void test_cyclic;
    automatic CycleCheck check = new(12);  // x in [4:15]
    automatic int randomize_result;
    $display("Test randc jointly constrained with a rand variable (x + y == 15, y < 12)");
    for (int i = 0; i < 3 * 12; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(int'(x) + int'(y), 15);
      `checkd(y < 12, 1);
      check.add(int'(x));
    end
    `checkd(check.cycles, 3);
  endfunction
endclass

// Test: a one-bit randc variable jointly constrained with a rand variable
class RandcBit;
  randc bit b;
  rand bit [3:0] y;
  constraint c_y {
    b -> y > 5;
    !b -> y < 3;
  }

  function void test_cyclic;
    automatic CycleCheck check = new(2);
    automatic int randomize_result;
    $display("Test one-bit randc jointly constrained with a rand variable");
    for (int i = 0; i < 4 * 2; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(b ? y > 5 : y < 3, 1);
      check.add(int'(b));
    end
    `checkd(check.cycles, 4);
  endfunction
endclass

// Test: a state variable in the constraints changing mid-cycle starts a new cycle, which includes
// values outside the earlier constraints
class RandcState;
  randc bit [4:0] x;
  bit [4:0] lim = 6;
  constraint c_lim {
    x != 0;
    x < lim;
  }

  function void test_cyclic;
    automatic CycleCheck check = new(5);  // x in [1:5]
    automatic int randomize_result;
    $display("Test randc with a state variable in its constraints changing mid-cycle");
    for (int i = 0; i < 5 + 2; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `check_range(x, 1, 5);
      check.add(int'(x));
    end
    lim = 10;
    check.restart(9);  // x in [1:9]
    for (int i = 0; i < 2 * 9; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `check_range(x, 1, 9);
      check.add(int'(x));
    end
    `checkd(check.cycles, 3);
  endfunction
endclass

// Test: randomize() with mid-cycle takes a value its inline constraint allows, and the object's
// cycle goes on after it
class RandcInline;
  randc bit [3:0] x;
  constraint c_nz {x != 0;}

  function void test_cyclic;
    automatic CycleCheck check = new(15);
    automatic int randomize_result;
    $display("Test randc with randomize() with mid-cycle");
    for (int i = 0; i < 15 + 4; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(x == 0, 0);
      check.add(int'(x));
    end
    randomize_result = randomize() with {x < 4;};
    `checkd(randomize_result, 1);
    `check_range(x, 1, 3);
    for (int i = 0; i < 11 + 15; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(x == 0, 0);
      check.add(int'(x));
    end
    `checkd(check.cycles, 3);
  endfunction
endclass

// Test: rand_mode(0) on the randc variable mid-cycle holds its value, and a new cycle starts once
// it is random again
class RandcHeld;
  randc bit [3:0] x;
  constraint c_nz {x != 0;}

  function void test_cyclic;
    automatic CycleCheck check = new(15);
    automatic int randomize_result;
    automatic bit [3:0] held;
    $display("Test randc with rand_mode(0) mid-cycle");
    for (int i = 0; i < 15 + 6; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(x == 0, 0);
      check.add(int'(x));
    end
    held = x;
    x.rand_mode(0);
    for (int i = 0; i < 3; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(x, held);
    end
    x.rand_mode(1);
    check.restart(15);
    for (int i = 0; i < 2 * 15; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(x == 0, 0);
      check.add(int'(x));
    end
    `checkd(check.cycles, 3);
  endfunction
endclass

// Test: constraint_mode() toggled mid-cycle starts a new cycle over the values the constraints
// then allow
class RandcToggle;
  randc bit [3:0] x;
  constraint c_lo {x < 8;}

  function void test_cyclic;
    automatic CycleCheck check = new(8);
    automatic int randomize_result;
    $display("Test randc with constraint_mode() toggled mid-cycle");
    for (int i = 0; i < 8 + 3; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(x < 8, 1);
      check.add(int'(x));
    end
    c_lo.constraint_mode(0);
    check.restart(16);
    for (int i = 0; i < 2 * 16; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      check.add(int'(x));
    end
    c_lo.constraint_mode(1);
    check.restart(8);
    for (int i = 0; i < 2 * 8; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(x < 8, 1);
      check.add(int'(x));
    end
    `checkd(check.cycles, 5);
  endfunction
endclass

// Test: a randomize() that fails, as a state variable leaves the constraints unsatisfiable,
// leaves the randc variable unchanged and takes no value; the constraints differ, so the next
// randomize() starts a new cycle
class RandcFail;
  randc bit [3:0] x;
  bit block;
  constraint c_nz {
    x != 0;
    block -> x == 0;
  }

  function void test_cyclic;
    automatic CycleCheck check = new(15);
    automatic int randomize_result;
    automatic bit [3:0] prior;
    $display("Test randc with a randomize() that fails mid-cycle");
    for (int i = 0; i < 15 + 5; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(x == 0, 0);
      check.add(int'(x));
    end
    prior = x;
    block = 1;
    randomize_result = randomize();
    `checkd(randomize_result, 0);
    `checkd(x, prior);
    block = 0;
    check.restart(15);
    for (int i = 0; i < 2 * 15; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(x == 0, 0);
      check.add(int'(x));
    end
    `checkd(check.cycles, 3);
  endfunction
endclass

// Test: randc with a few legal values among many
class RandcSparse;
  randc bit [7:0] x;
  constraint c_few {x inside {5, 40, 70, 130, 190, 230, 11, 160, 88, 222};}

  function void test_cyclic;
    automatic CycleCheck check = new(10);
    automatic int randomize_result;
    $display("Test randc with 10 legal values of 256");
    for (int i = 0; i < 4 * 10; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(x inside {5, 40, 70, 130, 190, 230, 11, 160, 88, 222}, 1);
      check.add(int'(x));
    end
    `checkd(check.cycles, 4);
  endfunction
endclass

// Test: randc in an object with a soft constraint
class RandcSoft;
  randc bit [3:0] x;
  rand bit [3:0] y;
  constraint c_nz {x != 0;}
  constraint c_soft {soft y == 3;}

  function void test_cyclic;
    automatic CycleCheck check = new(15);
    automatic int randomize_result;
    $display("Test randc in an object with a soft constraint");
    for (int i = 0; i < 3 * 15; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(x == 0, 0);
      `checkd(y, 3);
      check.add(int'(x));
    end
    `checkd(check.cycles, 3);
  endfunction
endclass

// Test: randc in an object with a uniqueness group
class RandcUnique;
  randc bit [2:0] x;
  rand bit [2:0] arr[3];
  constraint c_u {
    unique {arr};
    x != 0;
  }

  function void test_cyclic;
    automatic CycleCheck check = new(7);
    automatic int randomize_result;
    $display("Test randc in an object with a uniqueness group");
    for (int i = 0; i < 3 * 7; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(x == 0, 0);
      `checkd(arr[0] == arr[1], 0);
      `checkd(arr[0] == arr[2], 0);
      `checkd(arr[1] == arr[2], 0);
      check.add(int'(x));
    end
    `checkd(check.cycles, 3);
  endfunction
endclass

// Test: randc with another rand variable held by rand_mode(0)
class RandcFrozen;
  randc bit [3:0] x;
  rand bit [3:0] y;
  constraint c_ne {x != y;}

  function void test_cyclic;
    automatic CycleCheck check = new(15);  // x != 5
    automatic int randomize_result;
    $display("Test randc with another rand variable held by rand_mode(0)");
    y = 5;
    y.rand_mode(0);
    for (int i = 0; i < 3 * 15; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(y, 5);
      `checkd(x == 5, 0);
      check.add(int'(x));
    end
    `checkd(check.cycles, 3);
  endfunction
endclass

// Test: two randc variables constrained together
class RandcPair;
  randc bit [2:0] x;
  randc bit [2:0] y;
  constraint c_pair {
    x != 0;
    x != y;
  }

  function void test_cyclic;
    automatic CycleCheck check = new(7);
    automatic int randomize_result;
    $display("Test two randc variables constrained together");
    for (int i = 0; i < 3 * 7; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(x == 0, 0);
      `checkd(x == y, 0);
      check.add(int'(x));
    end
    `checkd(check.cycles, 3);
  endfunction
endclass

// Test: randomize(null) mid-cycle checks the values and takes no value of the cycle
class RandcCheckOnly;
  randc bit [3:0] x;
  constraint c_nz {x != 0;}

  function void test_cyclic;
    automatic CycleCheck check = new(15);
    automatic int randomize_result;
    automatic bit [3:0] prior;
    $display("Test randc with randomize(null) mid-cycle");
    for (int i = 0; i < 7; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(x == 0, 0);
      check.add(int'(x));
    end
    prior = x;
    randomize_result = randomize(null);
    `checkd(randomize_result, 1);
    `checkd(x, prior);
    for (int i = 0; i < 8 + 15; ++i) begin
      randomize_result = randomize();
      `checkd(randomize_result, 1);
      `checkd(x == 0, 0);
      check.add(int'(x));
    end
    `checkd(check.cycles, 2);
  endfunction
endclass

module t;
  RandcRange rr;
  RandcSmall rs;
  RandcParent rp;
  RandcChild rc;
  RandcModeSwitch rms;
  RandcEnumConstrained rec;
  RandcDeep rd;

  initial begin
    rr = new;
    rr.test_cyclic();

    rs = new;
    rs.test_cyclic();

    rp = new;
    rp.test_cyclic();

    rc = new;
    rc.test_cyclic();

    rms = new;
    rms.test_mode_switch();

    rec = new;
    rec.test_cyclic();

    rd = new;
    rd.test_cyclic();

    begin
      automatic RandcJoint r = new;
      r.test_cyclic();
    end
    begin
      automatic RandcBit r = new;
      r.test_cyclic();
    end
    begin
      automatic RandcState r = new;
      r.test_cyclic();
    end
    begin
      automatic RandcInline r = new;
      r.test_cyclic();
    end
    begin
      automatic RandcHeld r = new;
      r.test_cyclic();
    end
    begin
      automatic RandcToggle r = new;
      r.test_cyclic();
    end
    begin
      automatic RandcFail r = new;
      r.test_cyclic();
    end
    begin
      automatic RandcSparse r = new;
      r.test_cyclic();
    end
    begin
      automatic RandcSoft r = new;
      r.test_cyclic();
    end
    begin
      automatic RandcUnique r = new;
      r.test_cyclic();
    end
    begin
      automatic RandcFrozen r = new;
      r.test_cyclic();
    end
    begin
      automatic RandcPair r = new;
      r.test_cyclic();
    end
    begin
      automatic RandcCheckOnly r = new;
      r.test_cyclic();
    end

    $write("*-* All Finished *-*\n");
    $finish();
  end
endmodule

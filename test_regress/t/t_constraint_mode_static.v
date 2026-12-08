// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH.
// SPDX-License-Identifier: CC0-1.0

// Test static constraint_mode() support per IEEE 1800-2023 18.4, 18.8
// Static constraint mode should be shared across all instances.

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class StaticConstraintTest;
  rand bit [7:0] value;

  // Static constraint - shared across all instances
  static constraint static_con {value inside {[10 : 15]};}

  // Non-static constraint for comparison
  constraint instance_con {value > 5;}
endclass

class ScopeMixed;
  rand bit [6:0] x;
  static constraint s {x < 7'd20;}
  constraint c {x > 7'd2;}
endclass
class ScopeOnly;
  rand bit [6:0] y;
  static constraint s {y == 7'd9;}
endclass
class ScopeHeld;
  rand bit [6:0] y;
  rand bit [6:0] v;
  static constraint s {y == 7'd9;}
  static constraint t {y < 7'd100;}
  constraint c {v == 7'd5;}
  function new();
    c.constraint_mode(0);
  endfunction
endclass
class ScopeHolder;
  rand ScopeHeld o = new;
endclass
class ScopeUser;
  rand ScopeHolder h = new;
  function void off();
    ScopeMixed::s.constraint_mode(0);
  endfunction
endclass
class ScopeOuter;
  rand ScopeHolder h = new;
endclass
class ScopeHeldNew extends ScopeHeld;
  static constraint s {y == 7'd4;}
endclass

module t;
  StaticConstraintTest obj1, obj2;
  int calls = 0;
  int picks = 0;

  function automatic bit next_mode();
    ++calls;
    return 1'b1;
  endfunction

  function automatic ScopeHeldNew pick(ScopeHeldNew h);
    ++picks;
    return h;
  endfunction

  initial begin : scope_and_object
    automatic ScopeMixed m = new;
    automatic ScopeOnly o = new;
    automatic ScopeUser u = new;
    automatic ScopeOuter so = new;
    automatic int randomize_result;
    randomize_result = so.randomize();
    ScopeMixed::s.constraint_mode(0);
    `checkd(ScopeMixed::s.constraint_mode(), 0);
    `checkd(m.s.constraint_mode(), 0);
    m.constraint_mode(next_mode());
    `checkd(calls, 1);
    `checkd(ScopeMixed::s.constraint_mode(), 1);
    `checkd(m.c.constraint_mode(), 1);
    u.off();
    `checkd(m.s.constraint_mode(), 0);
    m.constraint_mode(0);
    `checkd(ScopeMixed::s.constraint_mode() + m.c.constraint_mode(), 0);
    o.constraint_mode(0);
    `checkd(ScopeOnly::s.constraint_mode(), 0);
    o.constraint_mode(1);
    randomize_result = o.randomize();
    `checkd(o.y, 7'd9);
  end

  initial begin : holder_copy
    automatic ScopeHolder hd = new;
    automatic ScopeHeldNew hn = new;
    automatic ScopeHeld hh = hn;
    automatic ScopeUser su = new;
    automatic int randomize_result;
    automatic int differ = 0;
    ScopeHeld::s.constraint_mode(0);
    repeat (20) begin
      randomize_result = hd.randomize();
      `checkd(randomize_result, 1);
      if (hd.o.y != 7'd9 && hd.o.v != 7'd5) ++differ;
    end
    if (differ == 0) `stop;
    hd.o.s.constraint_mode(1);
    hd.o.c.constraint_mode(1);
    hd.constraint_mode(0);
    randomize_result = hd.randomize();
    `checkd(randomize_result, 1);
    `checkd(hd.o.y, 7'd9);
    `checkd(hd.o.v, 7'd5);
    pick(hn).constraint_mode(0);
    `checkd(picks, 1);
    `checkd(ScopeHeldNew::s.constraint_mode() + ScopeHeld::s.constraint_mode(), 1);
    `checkd(ScopeHeld::t.constraint_mode(), 0);
    hh.constraint_mode(1);
    `checkd(hn.c.constraint_mode(), 1);
    su.h.o.c.constraint_mode(1);
    randomize_result = su.randomize();
    `checkd(su.h.o.v, 7'd5);
  end

  initial begin
    obj1 = new();
    obj2 = new();

    // Test: Verify static constraint_mode getter works
    if (obj1.static_con.constraint_mode() != 1) $stop;
    if (obj2.static_con.constraint_mode() != 1) $stop;

    // Test: Disable static constraint on one instance
    obj1.static_con.constraint_mode(0);

    // Verify the state is shared across all instances
    if (obj1.static_con.constraint_mode() != 0) $stop;
    if (obj2.static_con.constraint_mode() != 0) $stop;

    // Test: Re-enable static constraint via different instance
    obj2.static_con.constraint_mode(1);

    // Verify state is updated for all instances
    if (obj1.static_con.constraint_mode() != 1) $stop;
    if (obj2.static_con.constraint_mode() != 1) $stop;

    // Test: Verify randomization respects constraint mode when enabled
    obj1.static_con.constraint_mode(1);
    obj1.instance_con.constraint_mode(1);
    for (int i = 0; i < 10; i++) begin
      void'(obj1.randomize());
      if (!(obj1.value inside {[10 : 15]})) $stop;
      if (!(obj1.value > 5)) $stop;
    end

    // Test: Disable static constraint and verify randomization changes
    obj1.static_con.constraint_mode(0);
    // With static_con disabled, value only needs to be > 5
    for (int i = 0; i < 10; i++) begin
      obj1.value = 1;  // Reset to low value
      void'(obj1.randomize());
      if (!(obj1.value > 5)) $stop;
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

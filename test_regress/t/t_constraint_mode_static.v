// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH.
// SPDX-License-Identifier: CC0-1.0

// Test static constraint_mode() support per IEEE 1800-2023 18.4, 18.8
// Static constraint mode should be shared across all instances.

class StaticConstraintTest;
  rand bit [7:0] value;

  // Static constraint - shared across all instances
  static constraint static_con {value inside {[10 : 15]};}

  // Non-static constraint for comparison
  constraint instance_con {value > 5;}
endclass

class StaticOnly;
  rand bit [4:0] value;
  static constraint static_con {value == 5'd19;}
endclass

class StaticBase;
  rand bit [6:0] value;
  static constraint base_con {value inside {[10 : 15]};}
endclass

class StaticMixed extends StaticBase;
  rand bit [6:0] other;
  static constraint derived_con {other == 7'd77;}
  constraint instance_con {other != 7'd76;}
  task disable_all();
    constraint_mode(0);
  endtask
endclass

class StaticSibling extends StaticBase;
  rand bit [6:0] other;
  static constraint sibling_con {other == 7'd33;}
endclass

class OverrideBase;
  rand bit [3:0] value;
  static constraint shared_con {value == 4'd7;}
endclass

class OverrideDerived extends OverrideBase;
  constraint shared_con {value != 4'd15;}
endclass

module t;
  StaticConstraintTest obj1, obj2;
  int mode_calls = 0;

  function automatic bit next_mode();
    mode_calls++;
    return 1'b0;
  endfunction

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

    // Test: Object form on a class with only static constraints affects all instances
    begin
      automatic StaticOnly only1 = new();
      automatic StaticOnly only2 = new();
      automatic int changed = 0;
      only1.constraint_mode(0);
      if (only2.static_con.constraint_mode() != 0) $stop;
      for (int i = 0; i < 20; i++) begin
        void'(only2.randomize());
        if (only2.value != 5'd19) changed++;
      end
      if (changed == 0) $stop;
      only2.constraint_mode(1);
      if (only1.static_con.constraint_mode() != 1) $stop;
      void'(only1.randomize());
      if (only1.value != 5'd19) $stop;
    end

    // Test: Object form sets inherited and own static constraints, not a sibling's
    begin
      automatic StaticMixed mixed1 = new();
      automatic StaticMixed mixed2 = new();
      automatic StaticSibling sibling = new();
      automatic StaticBase base = new();
      mixed1.constraint_mode(0);
      if (mixed1.instance_con.constraint_mode() != 0) $stop;
      if (mixed2.instance_con.constraint_mode() != 1) $stop;
      if (mixed2.derived_con.constraint_mode() != 0) $stop;
      if (base.base_con.constraint_mode() != 0) $stop;
      if (sibling.sibling_con.constraint_mode() != 1) $stop;
      mixed2.constraint_mode(1);
      if (sibling.base_con.constraint_mode() != 1) $stop;
      if (mixed1.derived_con.constraint_mode() != 1) $stop;
      if (mixed1.instance_con.constraint_mode() != 0) $stop;
      mixed2.disable_all();
      if (mixed1.derived_con.constraint_mode() != 0) $stop;
      if (mixed2.instance_con.constraint_mode() != 0) $stop;
      if (mixed1.randomize() != 1) $stop;
      base.base_con.constraint_mode(1);
      if (mixed1.randomize() != 1) $stop;
      if (!(mixed1.value inside {[10 : 15]})) $stop;
    end

    // Test: Object form leaves a base static constraint that the class overrides
    begin
      automatic OverrideBase obase = new();
      automatic OverrideDerived oderived = new();
      automatic OverrideBase ohandle = oderived;
      oderived.constraint_mode(0);
      if (oderived.shared_con.constraint_mode() != 0) $stop;
      if (obase.shared_con.constraint_mode() != 1) $stop;
      oderived.shared_con.constraint_mode(1);
      ohandle.constraint_mode(0);
      if (oderived.shared_con.constraint_mode() != 0) $stop;
      if (obase.shared_con.constraint_mode() != 1) $stop;
      for (int i = 0; i < 10; i++) begin
        void'(obase.randomize());
        if (obase.value != 4'd7) $stop;
      end
    end

    // Test: Object form evaluates its argument once
    begin
      automatic StaticMixed mixed = new();
      automatic bit modes[$] = '{1'b0, 1'b1};
      mixed.constraint_mode(next_mode());
      if (mode_calls != 1) $stop;
      if (mixed.instance_con.constraint_mode() != 0) $stop;
      if (mixed.derived_con.constraint_mode() != 0) $stop;
      mixed.constraint_mode(modes.pop_front());
      if (modes.size() != 1) $stop;
      if (mixed.base_con.constraint_mode() != 0) $stop;
      mixed.constraint_mode(modes.pop_front());
      if (modes.size() != 0) $stop;
      if (mixed.instance_con.constraint_mode() != 1) $stop;
      if (mixed.base_con.constraint_mode() != 1) $stop;
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

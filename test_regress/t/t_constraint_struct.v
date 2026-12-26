// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2025 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

typedef struct packed {
  bit [7:0] byte_value;
  int int_value;
} PackedStruct;

typedef struct {
  rand bit [7:0] byte_value;
  rand int int_value;
  int non_rand_value;  // Non-randomized member
} UnpackedStruct;

class PackedStructTest;
  rand PackedStruct packed_struct;

  function new();
    packed_struct.byte_value = 8'hA0;
    packed_struct.int_value = 0;
  endfunction

  // Constraint block for packed struct
  constraint packed_struct_constraint {
    packed_struct.byte_value == 8'hA0;
    packed_struct.int_value inside {[0 : 100]};
  }

  // Self-check function for packed struct
  function void check();
    if (packed_struct.byte_value != 8'hA0) $stop;
    if (!(packed_struct.int_value inside {[0 : 100]})) $stop;
  endfunction
endclass

class UnpackedStructTest;
  rand UnpackedStruct unpacked_struct;

  function new();
    unpacked_struct.byte_value = 8'h00;
    unpacked_struct.int_value = 0;
    unpacked_struct.non_rand_value = 42;
  endfunction

  // Constraint block for unpacked struct
  constraint unpacked_struct_constraint {
    unpacked_struct.byte_value inside {8'hA0, 8'hB0, 8'hC0};
    unpacked_struct.int_value inside {[50 : 150]};
  }

  // Self-check function for unpacked struct
  function void check();
    if (!(unpacked_struct.byte_value inside {8'hA0, 8'hB0, 8'hC0})) $stop;
    if (!(unpacked_struct.int_value inside {[50 : 150]})) $stop;
    if (unpacked_struct.non_rand_value != 42) $stop;  // Check non-randomized member
  endfunction
endclass

// Unpacked structs compared whole, directly and through a function
typedef struct {
  rand bit [3:0] a;
  rand bit [6:0] b;
} PairStruct;

typedef struct {
  rand PairStruct pair;
  rand bit [2:0] c;
} NestStruct;

class StructCompareTest;
  rand PairStruct pq[$];
  rand PairStruct s;
  PairStruct target;
  rand NestStruct n;
  NestStruct ntarget;
  rand bit same_pair;

  function bit same(PairStruct x, PairStruct y);
    return x == y;
  endfunction

  constraint c_func {
    pq[0].a == pq[1].a;
    pq[0].b inside {[0 : 1]};
    pq[1].b inside {[0 : 1]};
    same_pair == same(pq[0], pq[1]);
  }
  constraint c_whole {
    s != target;
    s.a == target.a;
    pq[2] == target;
    n == ntarget;
  }

  function new();
    pq = '{'{a: 1, b: 1}, '{a: 2, b: 2}, '{a: 3, b: 3}};
    target = '{a: 5, b: 9};
    ntarget = '{pair: '{a: 6, b: 10}, c: 3};
  endfunction
endclass

// A struct holding a queue, compared whole through a function
typedef struct {
  rand bit [7:0] y;
  rand bit [7:0] q[$];
} QueueStruct;

class QueueStructCompareTest;
  rand QueueStruct c;
  rand QueueStruct d;
  rand bit z;

  function bit same(QueueStruct x, QueueStruct y);
    return x == y;
  endfunction

  constraint c_func {z == same(c, d);}
endclass

// Structs holding fixed-size arrays, of integrals and of structs, compared whole: element by element
typedef struct {
  rand bit [3:0] arr[2];
  rand bit [2:0] grid[2][3];
  rand PairStruct pairs[3];
  rand bit [6:0] y;
} ArrayStruct;

class ArrayStructCompareTest;
  rand ArrayStruct s;
  rand ArrayStruct u;
  rand ArrayStruct w;
  ArrayStruct target;
  rand bit diff;
  constraint c_eq {s == target;}
  constraint c_neq {diff == (u != target);}
  constraint c_one_differs {
    w != target;
    w.y == target.y;
    foreach (w.arr[i]) w.arr[i] == target.arr[i];
    foreach (w.grid[i, j]) w.grid[i][j] == target.grid[i][j];
    w.pairs[0] == target.pairs[0];
    w.pairs[2] == target.pairs[2];
  }

  function new();
    target.arr = '{4'd3, 4'd4};
    foreach (target.grid[i, j]) target.grid[i][j] = 3'(i + j);
    foreach (target.pairs[i]) target.pairs[i] = '{a: 4'(i + 1), b: 7'(i + 5)};
    target.y = 7'd9;
  endfunction
endclass

// A struct holding an array, its rand_mode() off, compared whole
class HeldArrayStructTest;
  rand ArrayStruct s;
  ArrayStruct target;
  constraint c_eq {s == target;}
endclass

module t_constraint_struct;
  PackedStructTest packed_struct_test;
  UnpackedStructTest unpacked_struct_test;
  int success;

  initial begin
    // Test packed struct
    packed_struct_test = new();
    repeat (10) begin
      success = packed_struct_test.randomize();
      if (success == 0) $stop;
      packed_struct_test.check();  // Self-check for packed struct
    end

    // Test unpacked struct
    unpacked_struct_test = new();
    repeat (10) begin
      success = unpacked_struct_test.randomize();
      if (success == 0) $stop;
      unpacked_struct_test.check();  // Self-check for unpacked struct
    end

    // Test unpacked structs compared whole
    begin
      automatic StructCompareTest compare_test = new();
      automatic bit [1:0] seen = '0;
      repeat (20) begin
        success = compare_test.randomize();
        if (success == 0) $stop;
        if (compare_test.same_pair != (compare_test.pq[0] == compare_test.pq[1])) $stop;
        if (compare_test.s == compare_test.target) $stop;
        if (compare_test.s.a != compare_test.target.a) $stop;
        if (compare_test.pq[2] != compare_test.target) $stop;
        if (compare_test.n != compare_test.ntarget) $stop;
        seen[compare_test.same_pair] = 1'b1;
      end
      if (seen != 2'b11) $stop;
    end

    // Test a struct holding a queue compared whole, its operands held equal
    begin
      automatic QueueStructCompareTest queue_test = new();
      queue_test.c.y = 8'd2;
      queue_test.d.y = 8'd2;
      queue_test.c.rand_mode(0);
      queue_test.d.rand_mode(0);
      repeat (4) begin
        success = queue_test.randomize();
        if (success == 0) $stop;
        if (queue_test.z != 1'b1) $stop;
      end
    end

    // Test structs holding fixed-size arrays compared whole
    begin
      automatic ArrayStructCompareTest array_test = new();
      repeat (16) begin
        success = array_test.randomize();
        if (success == 0) $stop;
        if (array_test.s != array_test.target) $stop;
        if (array_test.diff != (array_test.u != array_test.target)) $stop;
        if (array_test.w == array_test.target) $stop;
        if (array_test.w.pairs[1] == array_test.target.pairs[1]) $stop;
      end
    end

    // Test a struct holding an array compared whole, its rand_mode() off
    begin
      automatic HeldArrayStructTest held_test = new();
      held_test.target.y = 7'd5;
      held_test.s = held_test.target;
      held_test.s.rand_mode(0);
      success = held_test.randomize();
      if (success == 0) $stop;
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

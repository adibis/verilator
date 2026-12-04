// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 by Wilson Snyder and Contributors
// SPDX-License-Identifier: CC0-1.0

// Test case for array reduction methods with 'with' clause in constraints (issue #6455)
// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class test_sum;
  rand byte array[5];
  rand byte repeated_value;

  constraint c {
    // Ensure exactly 3 occurrences of repeated_value using sum
    array.sum() with (int'(item == repeated_value)) == 3;

    // All other values should appear exactly once
    foreach (array[i]) {
      array[i] != repeated_value -> array.sum() with (int'(item == array[i])) == 1;
    }
  }

  function void verify();
    int count_map[byte];
    int repeated_count = 0;
    int i;

    i = randomize();
    `checkd(i, 1);

    // Count occurrences
    foreach (array[idx]) begin
      if (!count_map.exists(array[idx])) count_map[array[idx]] = 0;
      count_map[array[idx]]++;
    end

    // Check repeated_value appears exactly 3 times
    if (count_map.exists(repeated_value)) begin
      repeated_count = count_map[repeated_value];
      if (repeated_count != 3) begin
        $display("%%Error: sum test - repeated_value=%0d appears %0d times, expected 3",
                 repeated_value, repeated_count);
        $stop;
      end
    end
    else begin
      $display("%%Error: sum test - repeated_value=%0d doesn't appear in array", repeated_value);
      $stop;
    end

    // Check all other values appear exactly once
    foreach (count_map[val]) begin
      if (val != repeated_value && count_map[val] != 1) begin
        $display("%%Error: sum test - value=%0d appears %0d times, expected 1", val,
                 count_map[val]);
        $stop;
      end
    end
  endfunction
endclass

class test_product;
  rand bit [3:0] array[4];

  constraint c {
    // Product of non-zero elements should be <= 100
    array.product() with (item != 0 ? int'(item) : 1) <= 100;
    // At least 2 non-zero elements
    array.sum() with (int'(item != 0)) >= 2;
  }

  function void verify();
    int prod = 1;
    int nonzero_count = 0;
    int i;

    i = randomize();
    `checkd(i, 1);

    foreach (array[idx]) begin
      if (array[idx] != 0) begin
        prod *= array[idx];
        nonzero_count++;
      end
    end

    if (prod > 100) begin
      $display("%%Error: product test - product %0d > 100", prod);
      $stop;
    end

    if (nonzero_count < 2) begin
      $display("%%Error: product test - only %0d non-zero elements", nonzero_count);
      $stop;
    end
  endfunction
endclass

class test_and;
  rand bit [7:0] array[3];

  constraint c {
    // AND of all elements with a mask should equal specific value
    array.and() with (item & 8'hF0) == 8'h50;
  }

  function void verify();
    bit [7:0] result = 8'hFF;
    int i;

    i = randomize();
    `checkd(i, 1);

    foreach (array[idx]) begin
      result &= (array[idx] & 8'hF0);
    end

    if (result != 8'h50) begin
      $display("%%Error: and test - result 0x%0h != 0x50", result);
      $stop;
    end
  endfunction
endclass

class test_or;
  rand bit [7:0] array[3];

  constraint c {
    // OR of specific bits should set bit 3
    (array.or() with (item & 8'h08)) == 8'h08;
    // At least one element has bit 3 set
    array.sum() with (int'((item & 8'h08) != 0)) >= 1;
  }

  function void verify();
    bit [7:0] result = 8'h00;
    int i;

    i = randomize();
    `checkd(i, 1);

    foreach (array[idx]) begin
      result |= (array[idx] & 8'h08);
    end

    if (result != 8'h08) begin
      $display("%%Error: or test - result 0x%0h != 0x08", result);
      $stop;
    end
  endfunction
endclass

class test_xor;
  rand bit [7:0] array[4];

  constraint c {
    // XOR of all elements should be non-zero (parity check)
    array.xor() with (item) != 0;
    // Ensure some variation
    array.sum() with (int'(item != 0)) >= 2;
  }

  function void verify();
    bit [7:0] result = 8'h00;
    int i;

    i = randomize();
    `checkd(i, 1);

    foreach (array[idx]) begin
      result ^= array[idx];
    end

    if (result == 0) begin
      $display("%%Error: xor test - result is 0");
      $stop;
    end
  endfunction
endclass

class test_wildcard;
  rand int items[*];

  constraint c_count {items.sum() with (item == 5 ? 1 : 0) == 2;}

  function new();
    items[0] = 0;
    items[1] = 0;
    items[2] = 0;
  endfunction

  function void verify();
    int i;

    i = randomize();
    `checkd(i, 1);
    `checkd(items.num(), 3);
    `checkd(int'(items[0] == 5) + int'(items[1] == 5) + int'(items[2] == 5), 2);
  endfunction
endclass

class test_wildcard_ops;
  rand bit [6:0] w[*];
  int k3 = 3;
  bit [6:0] first_w3;
  int runs;
  int w3_changes;

  constraint c {
    w.sum() with (int'(item)) == 201;
    w.product() with (int'(item != 0)) == 1;
    w.and() with (item | 7'h3e) == 7'h3f;
    w.or() with (item & 7'h40) == 7'h40;
    w.xor() with (item[1]) == 1'b1;
    w[k3] < 7'd60;
  }

  function new();
    w[3] = 0;
    w[-1] = 0;
    w[40'h12_3456_789a] = 0;
  endfunction

  function void verify();
    bit [6:0] e[3];
    int i;

    i = randomize();
    `checkd(i, 1);
    `checkd(w.num(), 3);
    e = '{w[3], w[-1], w[40'h12_3456_789a]};
    `checkd(e.sum() with (int'(item)), 201);
    `checkd(e.product() with (int'(item != 0)), 1);
    `checkd(e.and() with (item | 7'h3e), 7'h3f);
    `checkd(e.or() with (item & 7'h40), 7'h40);
    `checkd(e.xor() with (item[1]), 1'b1);
    if (e[0] >= 7'd60) $stop;
    if (runs++ == 0) first_w3 = w[3];
    else if (w[3] != first_w3) ++w3_changes;
  endfunction
endclass

class test_wildcard_nowith;
  rand bit [7:0] w[*];

  constraint c {
    w.sum() == 8'd30;
    w[16'h0700] == 8'd4;
  }

  function new();
    w[1] = 0;
    w[2] = 0;
    w[9] = 0;
    w[16'h0700] = 0;
  endfunction

  function void verify();
    int i;

    i = randomize();
    `checkd(i, 1);
    `checkd(8'(w[1] + w[2] + w[9] + w[16'h0700]), 8'd30);
    `checkd(w[16'h0700], 8'd4);
  endfunction
endclass

class test_assoc_key;
  rand bit [4:0] l[longint];
  rand bit [4:0] s[string];
  rand bit [4:0] b[byte];

  constraint c {
    l.sum() with (int'(item)) == 45;
    s.xor() with (item) == 5'h15;
    b.sum() with (item.index < 0 ? int'(item) : 0) == 0;
    b.sum() with (int'(item)) == 20;
  }

  function new();
    l[64'h1_0000_0003] = 0;
    l[-2] = 0;
    s["a"] = 0;
    s["bb"] = 0;
    b[-1] = 0;
    b[5] = 0;
  endfunction

  function void verify();
    int i;

    i = randomize();
    `checkd(i, 1);
    `checkd(int'(l[64'h1_0000_0003]) + int'(l[-2]), 45);
    `checkd(s["a"] ^ s["bb"], 5'h15);
    `checkd(b[-1], 5'd0);
    `checkd(b[5], 5'd20);
  endfunction
endclass

module t;
  test_sum sum_inst;
  test_product product_inst;
  test_and and_inst;
  test_or or_inst;
  test_xor xor_inst;
  test_wildcard wildcard_inst;
  test_wildcard_ops wildcard_ops_inst;
  test_wildcard_nowith wildcard_nowith_inst;
  test_assoc_key assoc_key_inst;

  initial begin
    // Test sum
    sum_inst = new();
    repeat (20) sum_inst.verify();
    $display("sum test PASSED");

    // Test product
    product_inst = new();
    repeat (20) product_inst.verify();
    $display("product test PASSED");

    // Test and
    and_inst = new();
    repeat (20) and_inst.verify();
    $display("and test PASSED");

    // Test or
    or_inst = new();
    repeat (20) or_inst.verify();
    $display("or test PASSED");

    // Test xor
    xor_inst = new();
    repeat (20) xor_inst.verify();
    $display("xor test PASSED");

    wildcard_inst = new();
    repeat (20) wildcard_inst.verify();
    $display("wildcard test PASSED");

    wildcard_ops_inst = new();
    repeat (20) wildcard_ops_inst.verify();
    if (wildcard_ops_inst.w3_changes == 0) $stop;
    $display("wildcard ops test PASSED");

    wildcard_nowith_inst = new();
    repeat (20) wildcard_nowith_inst.verify();
    $display("wildcard no-with test PASSED");

    assoc_key_inst = new();
    repeat (20) assoc_key_inst.verify();
    $display("assoc key test PASSED");

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

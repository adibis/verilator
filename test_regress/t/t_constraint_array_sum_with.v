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

class test_low_bound;
  rand bit [4:0] desc[3:1];
  rand bit [4:0] asc[2:5];
  rand bit [6:0] neg[1:-1];
  bit seen[int];

  constraint c {
    foreach (desc[i]) desc[i] inside {[1:7]};
    desc.sum() with (item.index == 3 ? int'(item) : 0) == 5;
    desc.product() with (item.index == 1 ? int'(item) : 1) == 3;
    asc.sum() with (int'(item) * item.index) == 120;
    asc.xor() with (item.index == 5 ? int'(item) : 0) == 9;
    asc.and() with (item.index == 2 ? int'(item) : 31) == 4;
    neg.or() with (item.index == -1 ? int'(item) : 0) == 6;
  }

  function void verify();
    int i;
    int wsum;

    i = randomize();
    `checkd(i, 1);
    `checkd(desc[3], 5);
    `checkd(desc[1], 3);
    `checkd(asc[5], 9);
    `checkd(asc[2], 4);
    `checkd(neg[-1], 6);
    wsum = 0;
    foreach (asc[idx]) wsum += asc[idx] * idx;
    `checkd(wsum, 120);
    seen[int'(desc[2])] = 1;
  endfunction
endclass

typedef struct {
  rand int val;
  rand bit [6:0] flags;
} item_t;

class test_struct_fixed;
  rand item_t items[12];
  rand item_t grid[2][10];
  rand item_t wide[0:19];
  rand item_t few[8];
  rand bit [2:0] sel[8];
  bit en = 0;
  constraint c {
    items.sum() with (item.val) == 50;
    items.xor() with (item.flags) == 7'h55;
    foreach (items[i]) items[i].val inside {[0 : 9]};
    foreach (grid[i, j]) grid[i][j].val == i * 10 + j;
    wide.sum() with (int'(item.flags)) == 1000;
    foreach (items[i]) en -> items[i].val == 99;
    foreach (sel[i]) few[i].val == i;
  }

  function void verify();
    int total = 0;
    bit [6:0] parity = 0;
    int i;

    i = randomize();
    `checkd(i, 1);
    foreach (items[i]) begin
      total += items[i].val;
      parity ^= items[i].flags;
    end
    `checkd(total, 50);
    `checkd(parity, 7'h55);
    foreach (grid[i, j]) `checkd(grid[i][j].val, i * 10 + j);
    total = 0;
    foreach (wide[i]) total += int'(wide[i].flags);
    `checkd(total, 1000);
    foreach (few[i]) `checkd(few[i].val, i);
  endfunction
endclass

typedef struct packed {
  bit [6:0] val;
} packed_t;

typedef enum bit [1:0] {
  E0,
  E1,
  E2
} e_t;

typedef struct {
  rand int val;
  rand e_t kind;
} enum_item_t;

typedef struct {
  rand int val;
  bit [6:0] tag;
} state_item_t;

typedef struct {
  rand int val;
  rand state_item_t inner;
} nested_item_t;

typedef struct {rand item_t arr[8];} holder_t;

typedef struct {
  rand int val;
  rand item_t inner;
  rand packed_t bits;
} deep_item_t;

typedef struct {
  rand int val;
  randc bit [2:0] cyc;
} cyc_item_t;

class holder_c;
  rand item_t arr[8];
endclass

// Struct arrays of other sizes, ranges and kinds
class test_struct_kept;
  rand item_t one[1];
  rand item_t sq[3][3];
  rand item_t offset[1:8];
  static rand item_t shared[8];
  rand packed_t packed_items[8];
  rand enum_item_t enum_items[8];
  rand state_item_t state_items[8];
  rand nested_item_t nested_items[8];
  rand holder_t holder;
  rand deep_item_t deep_items[8];
  rand cyc_item_t cyc_items[8];
  randc item_t cyc_root[8];
  rand item_t plain8[8];
  rand holder_c handle = new;
  int k = 2;
  constraint c {
    foreach (one[i]) one[i].val == 5;
    foreach (sq[i, j]) sq[j][i].val == i * 3 + j;
    foreach (offset[i]) offset[i].val == i;
    foreach (shared[i]) shared[i].val == i;
    foreach (packed_items[i]) packed_items[i].val == 7'(i);
    foreach (enum_items[i]) enum_items[i].val == i;
    foreach (state_items[i]) state_items[i].val == i;
    foreach (nested_items[i]) nested_items[i].val == i;
    foreach (holder.arr[i]) holder.arr[i].val == i;
    foreach (deep_items[i]) deep_items[i].val == i;
    foreach (cyc_items[i]) cyc_items[i].val == i;
    foreach (cyc_root[i]) cyc_root[i].val == i;
    plain8[3].val == 5;
    plain8[k].val == 7;
    foreach (plain8[i]) plain8[i[3:1]].flags inside {[0 : 3]};
    foreach (handle.arr[i]) handle.arr[i].val == i;
  }
  function void verify();
    int ok;
    ok = randomize();
    `checkd(ok, 1);
    `checkd(one[0].val, 5);
    foreach (sq[i, j]) `checkd(sq[j][i].val, i * 3 + j);
    foreach (offset[i]) `checkd(offset[i].val, i);
    foreach (shared[i]) `checkd(shared[i].val, i);
    foreach (packed_items[i]) `checkd(packed_items[i].val, 7'(i));
    foreach (enum_items[i]) `checkd(enum_items[i].val, i);
    foreach (state_items[i]) `checkd(state_items[i].val, i);
    foreach (nested_items[i]) `checkd(nested_items[i].val, i);
    foreach (holder.arr[i]) `checkd(holder.arr[i].val, i);
    foreach (deep_items[i]) `checkd(deep_items[i].val, i);
    foreach (cyc_items[i]) `checkd(cyc_items[i].val, i);
    foreach (cyc_root[i]) `checkd(cyc_root[i].val, i);
    `checkd(plain8[3].val, 5);
    `checkd(plain8[2].val, 7);
    for (int i = 0; i < 4; ++i) `checkd(plain8[i].flags < 4, 1'b1);
    foreach (handle.arr[i]) `checkd(handle.arr[i].val, i);
  endfunction
endclass

// Static struct array, the only struct array of its class
class test_struct_static;
  static rand item_t sa[8];
  rand bit [3:0] other;
  constraint c {foreach (sa[i]) sa[i].val == i + 3;}
endclass

class test_struct_large;
  rand item_t big[65];
  constraint c {foreach (big[i]) big[i].flags == 7'(i);}
endclass

class test_state_sub;
  rand bit [2:0] r;
  bit [2:0] nv = 3'd4;
endclass

class test_state;
  rand bit [4:0] array[3];
  rand test_state_sub sub;
  bit [4:0] table_m[int];
  bit [6:0] scale;
  int offs[3];
  int q[$] = '{1, 2, 3};

  // Non-random variables read in 'with' keep their values
  constraint c {
    array.sum() with (int'(item) + int'(table_m[item.index]) + offs[item.index] * scale) == 40;
    array.sum() with (int'(table_m[item.index + 10])) == 0;
    array.sum() with ((int'(item) + int'(sub.r)) * sub.nv) == 100;
    array.sum() with (int'(item) * offs[1]) == 0;
  }
  constraint c_off { array.sum() with (q[item] + int'(q[0][item])) == 1; }

  function new();
    table_m[0] = 5'd1;
    table_m[1] = 5'd2;
    table_m[2] = 5'd3;
    offs = '{1, 0, 2};
    scale = 7'd3;
    sub = new;
    c_off.constraint_mode(0);
  endfunction

  function void verify();
    int i;
    int found[$];

    // A procedural 'with' reading scale leaves the constraint reading it as a value
    found = offs.find_index with (item.index > scale);
    `checkd(found.size(), 0);
    i = randomize();
    `checkd(i, 1);
    `checkd(table_m.num(), 3);
    `checkd(table_m[2], 5'd3);
    `checkd(offs[2], 2);
    `checkd(scale, 7'd3);
    `checkd(sub.nv, 3'd4);
    `checkd(array[0] + array[1] + array[2], 25);
  endfunction
endclass

class test_state_forms;
  rand bit [6:0] b[4];
  rand bit [3:0] d[4];
  rand bit [3:0] e[3], f[3], g[3];
  rand bit [64:0] wide[3];
  rand bit [2:0] m[3][2];
  int lim = -1;
  int s = 3;
  int key[int];
  bit [2:0] t[2] = '{3'd1, 3'd2};
  int lims[3] = '{3, 5, 7};
  bit [1:0] two = 2'b01;

  // Non-random variables keep their values whatever the result width
  constraint c {
    b.xor() with (item ^ 7'(key[item.index])) == 7'h55;
    wide.sum() with (item + 65'(s)) == 65'd99;
    b.sum() with (int'(longint'((item.index + {item[0], 1'b1} - {item[0], 1'b1} + 1)
                                * {item[0], 1'b1} / {item[0], 1'b1} % 3 >> 1))
                  + int'(longint'(int'(item.index))) + int'(item.index[1])) == 9;
  }

  // Non-random variables combined with the index as signed values, read past their end, read as
  // a whole unpacked array, or read with one of those
  constraint c_kept {
    foreach (e[i]) e[i] <= 9;
    e.sum() with ((item.index > lim) ? int'(item) : 0) == 15;
    d.sum() with (lims[item.index] + int'(two[item.index])) == 16;
    m.sum() with (int'(item == t) + int'(t[two[0]]) + lims.sum(y) with (y - y)) == 8;
    f.sum() with (int'(item) + lim) == 3;
    g.sum() with (int'(item) + int'(item[0]) + int'(s[item.index]) + inc(key.sum())) == 41;
  }

  function int inc(int v);
    return v + 1;
  endfunction

  constraint c_off { b.sum() with (int'(t[0][item.index])) == 0; }

  function new();
    foreach (b[i]) key[i] = i + 1;
    c_off.constraint_mode(0);
  endfunction

  function void verify();
    int i;
    bit [6:0] x;

    i = randomize();
    `checkd(i, 1);
    `checkd(s, 3);
    `checkd(key.num(), 4);
    `checkd(key[3], 4);
    x = 0;
    foreach (b[j]) x ^= b[j] ^ 7'(key[j]);
    `checkd(x, 7'h55);
    `checkd(wide.sum(), 65'd90);
    i = 0;
    foreach (e[j]) i += (j > lim) ? int'(e[j]) : 0;
    `checkd(i, 15);
    `checkd(f.sum() with (int'(item)) + 3 * lim, 3);
    `checkd(g.sum() with (int'(item) + int'(item[0])), 6);
  endfunction
endclass

class test_low_index;
  rand bit [3:0] a[1:3];
  int t[8] = '{1, 2, 3, 4, 5, 6, 7, 8};
  int v = 1;
  int k = 18;
  rand int y;
  constraint c {
    foreach (a[i]) a[i] <= 9;
    a.sum(x) with (int'(x) + t[x.index]) == k;
    y == a.sum(x) with (x.index + v);
  }

  function void verify();
    int randomize_result;
    randomize_result = randomize();
    `checkd(randomize_result, 1);
    `checkd(int'(a[1]) + int'(a[2]) + int'(a[3]), 9);
    `checkd(t[1] + t[2] + t[3] + v, 10);
    `checkd(y, 9);
  endfunction
endclass

class test_inline;
  rand bit [3:0] a[3];
  rand bit [3:0] rl;
  constraint c_rng {foreach (a[i]) a[i] <= 9;}
endclass

// item.index is the declared index, an int
class test_index;
  rand byte a[6:4];
  rand byte n[-2:1];
  rand byte b[3];
  rand int x, y, w, v, sk;
  rand bit [3:0] da[], dd[];
  rand bit [6:0] ca[3];
  int cb[] = '{2, 5, 8};
  bit [127:0] cs = {8{16'h5a5a}};
  rand int t3;
  rand bit [32:0] wk;
  rand bit [3:0] na[-1:1];
  bit [1:0] bs = 2'b01, bt = 2'b01;
  rand bit [3:0] ma[0:-2];
  int msb[2] = '{1, 0};
  rand int mk;

  static function int nested_f(byte p[6:4], byte q[3]);
    return p.sum(e) with (q.sum() with (int'(e.index)));
  endfunction

  constraint c_vals {
    foreach (a[i]) a[i] == 8'(i);
    foreach (n[i]) n[i] == 8'(i + 3);
    foreach (ca[i]) ca[i] <= 9;
  }
  constraint c_index {
    x == a.sum() with (int'(item));
    y == n.sum() with (item.index < 0 ? int'(item) : 0);
    w == a.sum(e) with (b.sum() with (int'(e.index)));
    v == nested_f(a, b);
    da.sum(e) with (dd.sum(f) with (f.index == e.index ? int'(f) : 0)) == 6;
    ca.sum() with (cb.sum(y) with (y > int'(item) ? 1 : 0)) == 4;
    t3 == ca.sum(x) with (b.sum(y) with (da.sum(z) with (int'(z) + int'(y) + int'(x))));
    wk == ca.sum() with (item.index < 2 ? 33'(item) : 33'(cs[item]));
    // A bit position past the end reads 0
    b.sum() with (int'(bs[item.index])) == 1;
    na.sum() with (int'(bt[item.index])) == 1;
    // A state reduction read in a term is a value
    mk == ma.sum(x) with (((x.index * msb.sum()) < 0) ? int'(x) : 0);
    soft sk == b.sum() with (item.index < 2 ? int'(item) : 0);
  }

  function new();
    da = new[2];
    dd = new[2];
  endfunction

  function void verify();
    int randomize_result;
    randomize_result = randomize();
    `checkd(randomize_result, 1);
    `checkd(x == 15 && y == 3 && w == 45 && v == 45 && sk == int'(b[0]) + int'(b[1]), 1);
    `checkd(ca.sum() with (cb.sum(y) with (y > int'(item) ? 1 : 0)), 4);
    `checkd(t3, ca.sum(x) with (b.sum(y) with (da.sum(z) with (int'(z) + int'(y) + int'(x)))));
    `checkd(mk == int'(ma[-1]) + int'(ma[-2]) && msb[0] == 1, 1);
    `checkd(int'(dd[0]) + int'(dd[1]), 6);
  endfunction
endclass

module t;
  test_sum sum_inst;
  test_product product_inst;
  test_and and_inst;
  test_or or_inst;
  test_xor xor_inst;
  test_low_bound low_bound_inst;
  test_state state_inst;
  test_state_forms forms_inst;
  test_inline inline_inst;
  int randomize_result;
  bit [2:0] xs[2];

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

    low_bound_inst = new();
    repeat (20) low_bound_inst.verify();
    `checkd(low_bound_inst.seen.size() > 1, 1);
    $display("low bound test PASSED");
    begin
      automatic test_struct_fixed fixed_inst = new();
      automatic int first;
      automatic bit varied = 0;
      fixed_inst.verify();
      first = fixed_inst.items[0].val;
      repeat (20) begin
        fixed_inst.verify();
        if (fixed_inst.items[0].val != first) varied = 1;
      end
      `checkd(varied, 1);
    end
    begin
      automatic test_struct_kept kept_inst = new();
      repeat (3) kept_inst.verify();
    end
    begin
      automatic test_struct_static static_inst = new();
      automatic int ok;
      repeat (4) begin
        ok = static_inst.randomize();
        `checkd(ok, 1);
        foreach (test_struct_static::sa[i]) `checkd(test_struct_static::sa[i].val, i + 3);
      end
    end
    begin
      automatic test_struct_large large_inst = new();
      automatic int ok;
      ok = large_inst.randomize();
      `checkd(ok, 1);
      foreach (large_inst.big[i]) `checkd(large_inst.big[i].flags, 7'(i));
    end
    $display("struct test PASSED");
    // Test non-random variables
    state_inst = new();
    repeat (20) state_inst.verify();

    forms_inst = new();
    repeat (10) forms_inst.verify();
    begin
      automatic test_index index_inst = new();
      automatic test_low_index low_inst = new();
      repeat (5) index_inst.verify();
      repeat (5) low_inst.verify();
    end

    // A random member read through the handle of the object being randomized
    inline_inst = new();
    repeat (10) begin
      randomize_result = inline_inst.randomize() with {
        a.sum(x) with (int'(x) + int'(inline_inst.rl)) == 20;
      };
      `checkd(randomize_result, 1);
      `checkd(int'(inline_inst.a[0]) + int'(inline_inst.a[1]) + int'(inline_inst.a[2])
              + 3 * int'(inline_inst.rl), 20);
    end
    randomize_result = std::randomize(xs) with { xs.sum() with (int'(item)) == 5; };
    `checkd(randomize_result, 1);
    `checkd(xs.sum() with (int'(item)), 5);
    begin
      // A std::randomize() reads item.index as the declared index
      automatic int ln[-3:-1] = '{4, 6, 9};
      randomize_result = std::randomize(xs) with {ln.sum() with (int'(item.index > 0)) == 0;};
      `checkd(randomize_result, 1);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

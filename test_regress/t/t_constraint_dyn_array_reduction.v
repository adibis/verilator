// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define checkh(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got='h%x exp='h%x\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// Test dynamic array reduction methods (xor, sum, and, or, product)
// without 'with' clause in constraints.
// Each method is tested in a separate class to avoid conflicting constraints.

module t;

  class XorTest;
    rand bit [7:0] data[];
    rand bit [7:0] result;
    function new();
      data = new[4];
    endfunction
    constraint c_size {data.size() == 4;}
    constraint c_xor {result == data.xor();}
  endclass

  class SumTest;
    rand bit [7:0] data[];
    rand bit [7:0] result;
    function new();
      data = new[4];
    endfunction
    constraint c_size {data.size() == 4;}
    constraint c_sum {result == data.sum();}
  endclass

  class AndTest;
    rand bit [7:0] data[];
    rand bit [7:0] result;
    function new();
      data = new[4];
    endfunction
    constraint c_size {data.size() == 4;}
    constraint c_and {result == data.and();}
  endclass

  class OrTest;
    rand bit [7:0] data[];
    rand bit [7:0] result;
    function new();
      data = new[4];
    endfunction
    constraint c_size {data.size() == 4;}
    constraint c_or {result == data.or();}
  endclass

  class ProductTest;
    rand bit [7:0] data[];
    rand bit [7:0] result;
    function new();
      data = new[4];
    endfunction
    constraint c_size {data.size() == 4;}
    constraint c_prod {result == data.product();}
  endclass

  class EmptyTest;
    rand bit [6:0] data[];
    rand bit [14:0] q[$];
    rand bit [6:0] r_xor, r_sum, r_or;
    rand bit [14:0] r_q;
    constraint c_red {
      r_xor == data.xor();
      r_sum == data.sum();
      r_or == data.or();
      r_q == q.sum();
    }
  endclass

  // Reductions of empty arrays that keep the existing encoding, while off
  class EmptyDormantTest;
    rand bit [6:0] data[];
    rand bit [6:0] sized[];
    rand bit [6:0] r;
    constraint c_size {sized.size() == 0;}
    constraint c_off {
      soft r == data.sum();
      r == data.product();
      r == data.and();
      r == sized.sum();
    }
  endclass

  class EmptyByteTest;
    rand bit [7:0] data[];
    rand bit [7:0] result, b00000001;
    constraint c_size {data.size() == 0;}
    constraint c_soft {
      soft result == 8'd2;
      soft result == data.product();
    }
  endclass

  initial begin
    static EmptyByteTest t_byte = new();
    int randomize_result;
    repeat (10) begin
      randomize_result = t_byte.randomize() with { disable soft b00000001; };
      `checkd(randomize_result, 1);
      `checkh(t_byte.result, 8'h1)
    end
  end

  initial begin
    static EmptyTest t_empty = new();
    static EmptyDormantTest t_dormant = new();
    int randomize_result;
    repeat (10) begin
      randomize_result = t_empty.randomize();
      `checkd(randomize_result, 1);
      `checkd(t_empty.data.size(), 0);
      `checkd(t_empty.q.size(), 0);
      `checkh(t_empty.r_xor, t_empty.data.xor())
      `checkh(t_empty.r_sum, t_empty.data.sum())
      `checkh(t_empty.r_or, t_empty.data.or())
      `checkh(t_empty.r_q, t_empty.q.sum())
    end
    t_dormant.c_off.constraint_mode(0);
    randomize_result = t_dormant.randomize();
    `checkd(randomize_result, 1);
  end

  initial begin
    static XorTest t_xor = new();
    static SumTest t_sum = new();
    static AndTest t_and = new();
    static OrTest t_or = new();
    static ProductTest t_prod = new();
    int randomize_result;

    repeat (10) begin
      bit [7:0] exp;
      int i;

      // Test xor
      randomize_result = t_xor.randomize();
      `checkd(randomize_result, 1);
      exp = 0;
      foreach (t_xor.data[i]) exp ^= t_xor.data[i];
      `checkh(t_xor.result, exp)

      // Test sum
      randomize_result = t_sum.randomize();
      `checkd(randomize_result, 1);
      exp = 0;
      foreach (t_sum.data[i]) exp += t_sum.data[i];
      `checkh(t_sum.result, exp)

      // Test and
      randomize_result = t_and.randomize();
      `checkd(randomize_result, 1);
      exp = 8'hff;
      foreach (t_and.data[i]) exp &= t_and.data[i];
      `checkh(t_and.result, exp)

      // Test or
      randomize_result = t_or.randomize();
      `checkd(randomize_result, 1);
      exp = 0;
      foreach (t_or.data[i]) exp |= t_or.data[i];
      `checkh(t_or.result, exp)

      // Test product
      randomize_result = t_prod.randomize();
      `checkd(randomize_result, 1);
      exp = 8'd1;
      foreach (t_prod.data[i]) exp *= t_prod.data[i];
      `checkh(t_prod.result, exp)
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end

endmodule

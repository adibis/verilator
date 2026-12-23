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

  // A container whose rand_mode is off is state (IEEE 1800-2023 18.8), so its
  // reductions (7.12.3) read its current values

  class QueSumFrozen;
    rand int q[$];
    rand int x;
    constraint c {x == q.sum();}
  endclass

  class QueAllFrozen;
    rand bit [6:0] q[$];
    rand bit [6:0] s, p, a, o, x;
    constraint c {
      s == q.sum();
      p == q.product();
      a == q.and();
      o == q.or();
      x == q.xor();
    }
  endclass

  class DynAllFrozen;
    rand bit [14:0] d[];
    rand bit [14:0] s, p, a, o, x;
    constraint c {
      s == d.sum();
      p == d.product();
      a == d.and();
      o == d.or();
      x == d.xor();
    }
  endclass

  class AssocSumFrozen;
    rand bit [7:0] m[int];
    rand bit [7:0] x;
    constraint c {x == m.sum();}
  endclass

  class QueInlineFrozen;
    rand bit [7:0] q[$];
    rand bit [7:0] x;
  endclass

  class Cfg;
    int q[$];
  endclass

  class Bounded;
    rand bit [7:0] x;
  endclass

  class QueWithSize;
    rand bit [7:0] q[$];
    rand bit [7:0] x;
    constraint c {x == q.sum();}
  endclass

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

    begin
      automatic QueSumFrozen obj = new;
      obj.q = '{1, 2, 3};
      obj.q.rand_mode(0);
      `checkd(obj.randomize(), 1)
      `checkd(obj.x, 6)
      `checkd(obj.q.size(), 3)
      `checkd(obj.q[2], 3)
      obj.q = '{10, 20, 30};
      // Only the variables named in the call are random (IEEE 1800-2023 18.11)
      obj.q.rand_mode(1);
      `checkd(obj.randomize(x), 1)
      `checkd(obj.x, 60)
      `checkd(obj.q.size(), 3)
      `checkd(obj.q[0], 10)
    end
    begin
      automatic QueAllFrozen obj = new;
      obj.q = '{7'h59, 7'h13, 7'h1d};
      obj.q.rand_mode(0);
      `checkd(obj.randomize(), 1)
      `checkh(obj.s, 7'h09)
      `checkh(obj.p, 7'h0f)
      `checkh(obj.a, 7'h11)
      `checkh(obj.o, 7'h5f)
      `checkh(obj.x, 7'h57)
      `checkd(obj.q.size(), 3)
      `checkh(obj.q[0], 7'h59)
    end
    begin
      automatic DynAllFrozen obj = new;
      obj.d = '{15'h7abd, 15'h3359, 15'h6aed};
      obj.d.rand_mode(0);
      `checkd(obj.randomize(), 1)
      `checkh(obj.s, 15'h1903)
      `checkh(obj.p, 15'h0391)
      `checkh(obj.a, 15'h2209)
      `checkh(obj.o, 15'h7bfd)
      `checkh(obj.x, 15'h2309)
      `checkd(obj.d.size(), 3)
      `checkh(obj.d[1], 15'h3359)
    end
    begin
      automatic AssocSumFrozen obj = new;
      obj.m[-4] = 8'h59;
      obj.m[7] = 8'h13;
      obj.m[1000] = 8'h1d;
      obj.m.rand_mode(0);
      `checkd(obj.randomize(), 1)
      `checkh(obj.x, 8'h89)
      `checkd(obj.m.size(), 3)
      `checkh(obj.m[1000], 8'h1d)
    end
    begin
      automatic QueInlineFrozen obj = new;
      obj.q = '{8'h59, 8'h13, 8'h1d};
      obj.q.rand_mode(0);
      `checkd(obj.randomize() with {x == q.sum();}, 1)
      `checkh(obj.x, 8'h89)
      `checkd(obj.q.size(), 3)
    end
    begin
      automatic QueWithSize obj = new;
      `checkd(obj.randomize() with {q.size() == 3;}, 1)
      `checkd(obj.q.size(), 3)
      `checkh(obj.x, obj.q.sum())
    end
    begin
      automatic Bounded obj = new;
      automatic Cfg cfg = new;
      cfg.q = '{4, 5, 6};
      `checkd(obj.randomize() with {x < 8'(cfg.q.size());}, 1)
      `checkd(obj.x < 3, 1)
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end

endmodule

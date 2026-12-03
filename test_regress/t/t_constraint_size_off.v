// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

typedef struct {rand bit [6:0] f;} elem_t;

class GuardOff;
  rand elem_t s[];
  rand bit [6:0] n;
  constraint c {if (s.size() > 1) s[1].f == 7'd17;}
  constraint d {n == 7'd8;}
endclass

class OneBlock;
  rand bit [6:0] da[];
  constraint c {
    da.size() == 3;
    da[2] == 99;
  }
endclass

class SizeOnly;
  rand bit [6:0] q[$];
  constraint cs {q.size() inside {[1 : 3]};}
endclass

class SizeOther;
  rand bit [6:0] da[];
  rand int n;
  constraint cs {da.size() == 3;}
  constraint e {
    n == da.size();
    n inside {[2 : 6]};
  }
  constraint ce {da[1] == 5;}
endclass

class SizeBase;
  rand bit [6:0] a[];
  rand bit [32:0] b[$];
  constraint ca {soft a.size() == 2;}
  static constraint cb {b.size() == 4;}
endclass
class ElemDerived extends SizeBase;
  constraint ce {
    a[0] == 7;
    b[3] == 33'h1_0000_0005;
  }
endclass

module t;
  initial begin
    begin : guard_off
      automatic GuardOff o = new;
      automatic int randomize_result;
      o.s = new[3];
      o.c.constraint_mode(0);
      randomize_result = o.randomize();
      `checkd(randomize_result, 1);
      `checkd(o.s.size(), 3);
      `checkd(o.n, 8);
    end
    begin : one_block
      automatic OneBlock o = new;
      automatic int randomize_result;
      o.da = new[5];
      o.c.constraint_mode(0);
      randomize_result = o.randomize();
      `checkd(randomize_result, 1);
      `checkd(o.da.size(), 5);
      o.c.constraint_mode(1);
      randomize_result = o.randomize();
      `checkd(randomize_result, 1);
      `checkd(o.da.size(), 3);
      `checkd(o.da[2], 99);
      o.c.constraint_mode(0);
      randomize_result = o.randomize();
      `checkd(randomize_result, 1);
      `checkd(o.da.size(), 3);
    end
    begin : size_only
      automatic SizeOnly o = new;
      automatic int randomize_result;
      automatic int size;
      repeat (4) begin
        o.cs.constraint_mode(1);
        randomize_result = o.randomize();
        `checkd(randomize_result, 1);
        if (o.q.size() < 1 || o.q.size() > 3) `stop;
        size = o.q.size();
        o.cs.constraint_mode(0);
        randomize_result = o.randomize();
        `checkd(randomize_result, 1);
        `checkd(o.q.size(), size);
      end
      o.q = '{1, 2, 3, 4};
      o.q.rand_mode(0);
      o.cs.constraint_mode(1);
      randomize_result = o.randomize();
      `checkd(randomize_result, 0);
      `checkd(o.q.size(), 4);
    end
    begin : size_other
      automatic SizeOther o = new;
      automatic int randomize_result;
      automatic int seen[int];
      o.da = new[9];
      o.cs.constraint_mode(0);
      repeat (30) begin
        randomize_result = o.randomize();
        `checkd(randomize_result, 1);
        `checkd(o.da.size(), o.n);
        if (o.n < 2 || o.n > 6) `stop;
        `checkd(o.da[1], 5);
        seen[o.n] = 1;
      end
      if (seen.size() < 3) `stop;
      o.da = new[4];
      o.da[1] = 9;
      o.e.constraint_mode(0);
      o.da.rand_mode(0);
      randomize_result = o.randomize();
      `checkd(randomize_result, 0);
      o.da.rand_mode(1);
      randomize_result = o.randomize();
      `checkd(randomize_result, 1);
      `checkd(o.da.size(), 4);
      `checkd(o.da[1], 5);
    end
    begin : base_derived
      automatic ElemDerived o = new;
      automatic int randomize_result;
      o.a = new[6];
      o.b = '{0, 0, 0, 0, 0, 0, 0};
      o.ca.constraint_mode(0);
      o.cb.constraint_mode(0);
      randomize_result = o.randomize();
      `checkd(randomize_result, 1);
      `checkd(o.a.size(), 6);
      `checkd(o.b.size(), 7);
      `checkd(o.a[0], 7);
      `checkd(o.b[3], 33'h1_0000_0005);
      o.ca.constraint_mode(1);
      randomize_result = o.randomize();
      `checkd(randomize_result, 1);
      `checkd(o.a.size(), 2);
      `checkd(o.b.size(), 7);
      o.cb.constraint_mode(1);
      randomize_result = o.randomize();
      `checkd(randomize_result, 1);
      `checkd(o.b.size(), 4);
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

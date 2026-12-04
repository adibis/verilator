// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class NeverIf;
  rand bit [6:0] da[];
  rand bit [3:0] x;
  constraint c {if (x > 4'd15) da.size() == 7;}
endclass

class NeverImpl;
  rand bit [5:1] q[$];
  rand bit [3:0] x;
  bit [3:0] y;
  constraint c {x > 4'd15 -> q.size() == 3;}
  constraint n {
    if (y > 4'd2) {
      if (x > 4'd15) q.size() == 5;
    }
    else {
      soft q.size() == 6;
    }
  }
endclass

class Sometimes;
  rand bit [32:0] da[];
  rand bit [3:0] x;
  constraint c {if (x > 4'd10) da.size() == 7;}
endclass

class OneOff;
  rand bit [6:0] da[];
  rand bit [3:0] x;
  constraint c {da.size() == 3;}
  constraint g {if (x > 4'd15) da.size() == 7;}
endclass

class StateGuard;
  rand bit [6:0] da[];
  rand bit [6:0] q[$];
  bit en;
  constraint c {
    if (en) da.size() == 6;
    q.size() inside {[1 : 4]};
  }
endclass

class Mixed;
  rand bit [6:0] da[];
  rand bit [6:0] w[3];
  rand bit [6:0] q[$];
  rand bit [3:0] x;
  constraint a {da.size() inside {[1 : 5]};}
  constraint g {if (x > 4'd15) da.size() == 7;}
  constraint f {foreach (w[i]) if (w[i] <= 7'h7f) q.size() == 3;}
endclass

class GuardBase;
  rand bit [6:0] da[];
  rand bit [3:0] x;
  constraint c {if (x > 4'd15) da.size() == 7;}
endclass
class GuardDerived extends GuardBase;
  rand bit [3:0] y;
  constraint d {y < 4'd4;}
endclass

module t;
  initial begin
    begin : never_if
      automatic NeverIf o = new;
      automatic int randomize_result;
      o.da = new[2];
      repeat (10) begin
        randomize_result = o.randomize();
        `checkd(randomize_result, 1);
        `checkd(o.da.size(), 2);
      end
    end
    begin : never_impl
      automatic NeverImpl o = new;
      automatic int randomize_result;
      o.q = '{1, 2};
      o.y = 3;
      repeat (10) begin
        randomize_result = o.randomize();
        `checkd(randomize_result, 1);
        `checkd(o.q.size(), 2);
      end
      o.y = 1;
      randomize_result = o.randomize();
      `checkd(randomize_result, 1);
      `checkd(o.q.size(), 6);
    end
    begin : sometimes
      automatic Sometimes o = new;
      automatic int randomize_result;
      automatic int prev;
      automatic int seen[int];
      o.da = new[2];
      repeat (40) begin
        prev = o.da.size();
        randomize_result = o.randomize();
        `checkd(randomize_result, 1);
        if (o.x > 4'd10) begin
          `checkd(o.da.size(), 7);
        end
        else if (o.da.size() != 7) begin
          `checkd(o.da.size(), prev);
        end
        seen[int'(o.x)] = 1;
      end
      if (seen.size() < 3) `stop;
      o.da = new[3];
      o.da.rand_mode(0);
      repeat (10) begin
        randomize_result = o.randomize();
        `checkd(randomize_result, 1);
        `checkd(o.da.size(), 3);
        if (o.x > 4'd10) `stop;
      end
    end
    begin : one_off
      automatic OneOff o = new;
      automatic int randomize_result;
      o.da = new[2];
      o.c.constraint_mode(0);
      randomize_result = o.randomize();
      `checkd(randomize_result, 1);
      `checkd(o.da.size(), 2);
      o.c.constraint_mode(1);
      randomize_result = o.randomize();
      `checkd(randomize_result, 1);
      `checkd(o.da.size(), 3);
    end
    begin : state_guard
      automatic StateGuard o = new;
      automatic int randomize_result;
      automatic int seen[int];
      o.da = new[2];
      repeat (20) begin
        randomize_result = o.randomize();
        `checkd(randomize_result, 1);
        `checkd(o.da.size(), 2);
        if (o.q.size() < 1 || o.q.size() > 4) `stop;
        seen[o.q.size()] = 1;
      end
      if (seen.size() < 2) `stop;
      o.en = 1;
      randomize_result = o.randomize();
      `checkd(randomize_result, 1);
      `checkd(o.da.size(), 6);
    end
    begin : mixed
      automatic Mixed o = new;
      automatic int randomize_result;
      automatic int seen[int];
      repeat (20) begin
        randomize_result = o.randomize();
        `checkd(randomize_result, 1);
        if (o.da.size() < 1 || o.da.size() > 5) `stop;
        `checkd(o.q.size(), 3);
        seen[o.da.size()] = 1;
      end
      if (seen.size() < 2) `stop;
    end
    begin : inherited
      automatic GuardDerived o = new;
      automatic int randomize_result;
      o.da = new[5];
      repeat (10) begin
        randomize_result = o.randomize();
        `checkd(randomize_result, 1);
        `checkd(o.da.size(), 5);
        if (o.y >= 4'd4) `stop;
      end
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

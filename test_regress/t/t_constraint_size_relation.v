// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class Relation;
  rand bit [6:0] v[];
  rand bit [2:0] x;
  rand bit [3:0] e[];
  constraint ec {
    e.size() == 2;
    foreach (e[i]) e[i] < 4'd9;
  }
  constraint s {v.size() == int'(x) + 1;}
endclass

class MultiRelation;
  rand bit [32:0] a[];
  rand bit [6:0] b[$];
  rand bit [5:1] c[];
  rand bit [3:0] x;
  constraint s {
    a.size() + b.size() == int'(x);
    b.size() < c.size();
    c.size() inside {[1 : 5]};
    x inside {[2 : 9]};
  }
  constraint ec {foreach (c[i]) c[i] > 5'd3;}
endclass

class SoftRelation;
  rand bit [6:0] v[];
  rand bit [3:0] x;
  rand bit [3:0] e[];
  constraint ec {
    e.size() == 2;
    foreach (e[i]) e[i] < 4'd9;
  }
  constraint s {
    soft v.size() == int'(x);
    x inside {[1 : 6]};
  }
endclass

class SumRelation;
  rand bit [6:0] v[];
  rand bit [2:0] e[];
  constraint ec {
    e.size() == 2;
    foreach (e[i]) e[i] inside {[1 : 3]};
  }
  constraint s {v.size() == e.sum() with (int'(item));}
endclass

class RandcBase;
  rand bit [6:0] v[];
  randc bit [2:0] rc;
  constraint s {v.size() == int'(rc);}
endclass
class RandcDerived extends RandcBase;
  rand bit [3:0] e[];
  constraint ec {
    e.size() == 3;
    foreach (e[i]) e[i] != 4'd5;
  }
endclass

module t;
  initial begin
    begin : relation
      automatic Relation o = new;
      automatic int randomize_result;
      automatic int seen[int];
      repeat (40) begin
        randomize_result = o.randomize();
        `checkd(randomize_result, 1);
        `checkd(o.v.size(), int'(o.x) + 1);
        seen[int'(o.x)] = 1;
      end
      if (seen.size() < 3) `stop;
    end
    begin : multi_relation
      automatic MultiRelation o = new;
      automatic int randomize_result;
      repeat (40) begin
        randomize_result = o.randomize();
        `checkd(randomize_result, 1);
        `checkd(o.a.size() + o.b.size(), int'(o.x));
        if (o.b.size() >= o.c.size()) `stop;
        foreach (o.c[i]) if (o.c[i] <= 5'd3) `stop;
      end
    end
    begin : soft_relation
      automatic SoftRelation o = new;
      automatic int randomize_result;
      repeat (40) begin
        randomize_result = o.randomize();
        `checkd(randomize_result, 1);
        `checkd(o.v.size(), int'(o.x));
      end
    end
    begin : sum_relation
      automatic SumRelation o;
      automatic int randomize_result;
      repeat (10) begin
        o = new;
        repeat (2) begin
          randomize_result = o.randomize();
          `checkd(randomize_result, 1);
          `checkd(o.v.size(), int'(o.e[0]) + int'(o.e[1]));
        end
      end
    end
    begin : randc_relation
      automatic RandcDerived o = new;
      automatic int randomize_result;
      automatic int seen[int];
      repeat (16) begin
        randomize_result = o.randomize();
        `checkd(randomize_result, 1);
        `checkd(o.v.size(), int'(o.rc));
        seen[int'(o.rc)] = 1;
      end
      if (seen.size() < 4) `stop;
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

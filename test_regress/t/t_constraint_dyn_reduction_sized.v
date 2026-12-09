// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

typedef enum bit [2:0] {A = 1, B = 3, D = 6} e_t;

virtual class CountBase;
  rand int items[];
  constraint c_size {items.size() inside {[5 : 7]};}
  pure constraint c_count;
endclass

class CountFives extends CountBase;
  rand bit [3:0] d[];
  rand bit [3:0] aa[int];
  constraint c_count {items.sum() with (int'(item == 5)) == 3;}
  constraint c_d {d.size() == 2; d.sum() with (int'(item)) == 2 * d.size();}
  constraint c_aa {aa.size() <= 2;}
endclass

class Guarded;
  rand bit en;
  rand int items[];
  constraint c_size {items.size() == 6;}
  constraint c_count {if (en) items.sum() with (int'(item == 5)) == 2;}
endclass

class InsideSized;
  rand int a[];
  rand int x;
  constraint c_size {a.size() == 4;}
  constraint c_x {x inside {a}; x > 1000;}
endclass

class SizeOnly;
  rand int a[];
  rand bit [6:0] b[$];
  rand int m;
  constraint c_size {a.size() == 2; b.size() == m; m inside {[1 : 6]};}
  constraint c_count {a.sum() with (int'(item == 1)) == 2;}
  constraint c_b {foreach (a[i]) a[i] < 100 + b.size();}
endclass

class SoftSize;
  rand int items[];
  rand int e[];
  constraint c_size {
    items.size() inside {[5 : 12]};
    soft items.size() == 10;
  }
  constraint c_count {foreach (items[i]) items[i] inside {[0 : 9]};}
  constraint c_fives {items.sum() with (int'(item == 5)) == 3;}
endclass

class TooFew;
  rand int items[];
  rand int more[$];
  rand int x;
  constraint c_size {items.size() == 2; more.size() == 1;}
  constraint c_more {more.sum() with (int'(item)) > 0;}
  constraint c_count {items.sum() with (int'(item == 5)) == 3 && x == 1;}
endclass

class TooFewChild extends TooFew;
endclass

class Open;
  rand bit [7:0] a[];
  constraint c_sum {a.sum() with (int'(item)) == 700;}
  constraint c_size {a.size() > 0;}
endclass

class EnumItems;
  rand e_t a[];
  constraint c_size {a.size() == 4;}
  constraint c_sum {a.sum() with (int'(item)) > 2;}
endclass

class BoundedItems;
  rand bit [7:0] q[$:3];
  constraint c_sum {q.sum() with (int'(item)) == 700;}
  constraint c_size {q.size() > 0;}
endclass

module t;
  task automatic check_unchanged(TooFew tf);
    int ok;
    tf.items = '{11};
    tf.more = '{1, 2};
    tf.x = 7;
    ok = tf.randomize();
    `checkd(ok, 0);
    `checkd(tf.items == '{11} && tf.more == '{1, 2} && tf.x == 7, 1);
  endtask

  initial begin
    automatic CountFives cf = new;
    automatic Guarded g = new;
    automatic InsideSized ins = new;
    automatic SizeOnly so = new;
    automatic SoftSize sf = new;
    automatic TooFew tf = new;
    automatic TooFewChild tfc = new;
    automatic Open op = new;
    automatic EnumItems ei = new;
    automatic BoundedItems bi = new;
    int ok;
    bit seen[int];
    repeat (20) begin
      cf.items.delete();
      ok = cf.randomize();
      `checkd(ok, 1);
      `checkd(cf.items.sum() with (int'(item == 5)), 3);
      seen[cf.items.size()] = 1;
      g.items.delete();
      ok = g.randomize() with {en == 1;};
      `checkd(ok, 1);
      `checkd(g.items.sum() with (int'(item == 5)), 2);
      ins.a.delete();
      ok = ins.randomize();
      `checkd(ok, 1);
      `checkd(ins.a.size() == 4 && ins.x inside {ins.a}, 1);
      so.a.delete();
      ok = so.randomize();
      `checkd(ok, 1);
      `checkd(so.a.size() == 2 && so.b.size() == so.m, 1);
      sf.items.delete();
      ok = sf.randomize();
      `checkd(ok, 1);
      `checkd(sf.items.size(), 10);
      `checkd(sf.items.sum() with (int'(item == 5)), 3);
      // No array grows past the larger of its size and the array limit
      ok = op.randomize();
      if (ok == 1) `checkd(op.a.sum() with (int'(item)), 700);
      // Enum elements and bounded queues keep their handling
      ok = ei.randomize();
      if (ok == 1) foreach (ei.a[i]) `checkd(ei.a[i] inside {A, B, D}, 1);
      ok = bi.randomize();
      if (ok == 1) `checkd(bi.q.size() <= 4, 1);
    end
    `checkd(seen.size(), 3);

    // No retry leaves out a soft constraint, one naming a size no other names, or an element select
    sf.items.delete();
    ok = sf.randomize() with {soft items.sum() with (int'(item == 6)) == 1;};
    `checkd(ok, 0);
    ok = sf.randomize() with {foreach (e[i]) e[i] < e.size() + 10;};
    `checkd(ok, 0);
    so.a.delete();
    ok = so.randomize() with {a.sum() with (int'(item == 1)) == 2 && b[0] == 7;};
    `checkd(ok, 0);
    // Nor a call that fails with the constraints over the elements disabled
    sf.c_count.constraint_mode(0);
    sf.c_fives.constraint_mode(0);
    ok = sf.randomize() with {items.size() == 13;};
    `checkd(ok, 0);

    // Failing keeps the previous values
    check_unchanged(tf);
    check_unchanged(tfc);

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on


class CountFives;
  rand int items[];
  constraint c_size {items.size() inside {[5 : 7]};}
  constraint c_count {items.sum() with (int'(item == 5)) == 3;}
endclass

class QueueParity;
  rand bit [6:0] q[$];
  constraint c_size {q.size() == 7;}
  constraint c_parity {q.sum() with (int'(item[0] == 0)) == 4;}
endclass

class OrXor;
  rand bit [6:0] a[];
  constraint c_size {a.size() == 3;}
  constraint c_or {(a.or() with (item & 7'h08)) == 7'h08;}
  constraint c_xor {(a.xor() with (item)) == 7'h55;}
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

class StructSum;
  typedef struct {rand int val;} cmd_t;
  rand cmd_t items[];
  constraint c_size {items.size() == 4;}
  constraint c_sum {items.sum() with (item.val) == 20;}
endclass

class OtherSized;
  rand int a[];
  rand bit [6:0] b[$];
  constraint c_size {
    a.size() == 2;
    b.size() == a.size() + 1;
  }
  constraint c_count {a.sum() with (int'(item == 1)) == 2;}
endclass

class TooFew;
  rand int items[];
  rand int x;
  constraint c_size {items.size() == 2;}
  constraint c_count {items.sum() with (int'(item == 5)) == 3 && x == 1;}
endclass

class SoftSize;
  rand int items[];
  constraint c_size {
    items.size() inside {[5 : 12]};
    soft items.size() == 10;
  }
  constraint c_count {items.sum() with (int'(item == 5)) == 3;}
endclass

module t;
  function automatic int count5(int a[]);
    count5 = 0;
    foreach (a[i]) if (a[i] == 5) ++count5;
  endfunction

  initial begin
    automatic CountFives cf = new;
    automatic QueueParity qp = new;
    automatic OrXor ox = new;
    automatic Guarded g = new;
    automatic InsideSized ins = new;
    automatic StructSum ss = new;
    automatic OtherSized os = new;
    automatic TooFew tf = new;
    automatic SoftSize so = new;
    int ok;
    int n;
    bit [6:0] acc;
    bit seen[int];
    repeat (20) begin
      ok = cf.randomize();
      `checkd(ok, 1);
      `checkd(count5(cf.items), 3);
      seen[cf.items.size()] = 1;

      ok = qp.randomize();
      `checkd(ok, 1);
      `checkd(qp.q.size(), 7);
      n = 0;
      foreach (qp.q[i]) if (qp.q[i][0] == 0) ++n;
      `checkd(n, 4);

      ok = ox.randomize();
      `checkd(ok, 1);
      acc = 0;
      foreach (ox.a[i]) acc |= ox.a[i] & 7'h08;
      `checkd(acc, 7'h08);
      acc = 0;
      foreach (ox.a[i]) acc ^= ox.a[i];
      `checkd(acc, 7'h55);

      ok = g.randomize() with {en == 1;};
      `checkd(ok, 1);
      `checkd(count5(g.items), 2);

      ok = ins.randomize();
      `checkd(ok, 1);
      `checkd(ins.a.size(), 4);
      `checkd(ins.x inside {ins.a}, 1);

      ok = ss.randomize();
      `checkd(ok, 1);
      n = 0;
      foreach (ss.items[i]) n += ss.items[i].val;
      `checkd(n, 20);

      ok = os.randomize();
      `checkd(ok, 1);
      `checkd(os.a.size(), 2);
      `checkd(os.b.size(), 3);

      ok = so.randomize();
      `checkd(ok, 1);
      `checkd(so.items.size(), 10);
      `checkd(count5(so.items), 3);
    end
    `checkd(seen.size(), 3);

    os = new;
    os.b = '{1, 2};
    os.b.rand_mode(0);
    ok = os.randomize();
    `checkd(ok, 0);
    `checkd(os.b.size(), 2);

    // Failing keeps the previous values
    tf.items = '{11};
    tf.x = 7;
    ok = tf.randomize();
    `checkd(ok, 0);
    `checkd(tf.items.size(), 1);
    `checkd(tf.items[0], 11);
    `checkd(tf.x, 7);

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

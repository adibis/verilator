// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// A state array in a 'unique' set takes part with its current values and is
// never written (IEEE 1800-2023 18.5.4).

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0)
// verilog_format: on

typedef bit [6:0] arr_t[3:1];

module t;
  class Fixed;
    rand bit [6:0] a[2];
    arr_t s;
    constraint c {
      unique {a, s};
      foreach (a[i]) a[i] < 6;
    }
  endclass

  task automatic test_fixed();
    Fixed o = new;
    int ok;
    bit [127:0] seen = 0;
    o.s = '{1, 3, 4};
    repeat (30) begin
      ok = o.randomize();
      `checkd(ok, 1);
      `checkd(o.s[3], 1);
      `checkd(o.s[2], 3);
      `checkd(o.s[1], 4);
      foreach (o.a[i]) begin
        `checkd(o.a[i] inside {0, 2, 5}, 1);
        seen[o.a[i]] = 1;
      end
      `checkd(o.a[0] == o.a[1], 0);
    end
    `checkd($countones(seen), 3);
    // Values that are not distinct make the constraint unsatisfiable
    o.s[2] = 1;
    o.a = '{9, 9};
    ok = o.randomize();
    `checkd(ok, 0);
    `checkd(o.s[2], 1);
    `checkd(o.a[0], 9);
    o.c.constraint_mode(0);
    ok = o.randomize();
    `checkd(ok, 1);
    `checkd(o.s[2], 1);
  endtask

  class Inline;
    rand bit [3:0] a[2];
    bit [3:0] s[2];
    static bit [3:0] g[2];
  endclass

  class Other;
    static bit [3:0] og[2] = '{1, 2};
  endclass

  task automatic test_inline();
    Inline o = new;
    int ok;
    o.s = '{3, 5};
    Inline::g = '{7, 9};
    repeat (20) begin
      ok = o.randomize() with {
        unique {a, s};
        unique {g, a};
      };
      `checkd(ok, 1);
      `checkd(o.s[1], 5);
      `checkd(Inline::g[1], 9);
      foreach (o.a[i]) `checkd(o.a[i] inside {3, 5, 7, 9}, 0);
    end
  endtask

  class Cond;
    rand bit [3:0] a[2];
    bit [3:0] s[2];
    rand bit [2:0] b[2];
    bit [2:0] t[2] = '{5, 6};
    bit en = 1;
    constraint c {if (en) unique {a, s};}
    constraint c_odd {if (en) unique {b, t};}
  endclass

  task automatic test_cond();
    Cond o = new;
    int ok;
    o.s = '{4, 4};
    ok = o.randomize();
    `checkd(ok, 0);
    o.en = 0;
    ok = o.randomize();
    `checkd(ok, 1);
    `checkd(o.s[0], 4);
    `checkd(o.s[1], 4);
    // Under the condition the state array keeps its values
    o.en = 1;
    o.s = '{1, 2};
    ok = o.randomize();
    `checkd(ok, 1);
    `checkd(o.s[0], 1);
    `checkd(o.s[1], 2);
    // The same for an element width that is not a multiple of 4
    o.t = '{3, 3};
    ok = o.randomize();
    `checkd(ok, 0);
    `checkd(o.t[0], 3);
    `checkd(o.t[1], 3);
  endtask

  class QueueState;
    rand bit [3:0] a[2];
    bit [3:0] q[$] = '{1, 2};
    constraint c {
      unique {a, q};
      unique {a, Other::og};
    }
  endclass

  // The elements of a rand array differ from those of a state queue, and from those of a
  // state array of another class, in the same unique
  task automatic test_queue();
    QueueState o = new;
    int ok;
    ok = o.randomize();
    `checkd(ok, 1);
    foreach (o.a[i]) foreach (o.q[j]) `checkd(o.a[i] == o.q[j], 0);
    foreach (o.a[i]) foreach (Other::og[j]) `checkd(o.a[i] == Other::og[j], 0);
  endtask

  class StateBase;
    bit [2:0] a[3] = '{1, 2, 3};
    constraint c_base {unique {a};}
  endclass

  class RandDerived extends StateBase;
    rand bit [2:0] a[3];
    constraint c_derived {a[0] < 4;}
  endclass

  // A derived rand array hiding a base state array of the same name is randomized
  task automatic test_hidden();
    RandDerived o = new;
    int ok;
    bit [7:0] seen = 0;
    repeat (20) begin
      ok = o.randomize();
      `checkd(ok, 1);
      `checkd(o.a[0] < 4, 1);
      seen[o.a[0]] = 1;
    end
    `checkd($countones(seen) > 1, 1);
  endtask

  class ArgList;
    rand bit [2:0] arr[7];
    rand bit [2:0] xa[1];
    constraint c {unique {arr, xa};}
  endclass

  class ModeOff;
    rand bit [2:0] fr[6];
    rand bit [2:0] ya[2];
    constraint c {unique {fr, ya};}
  endclass

  // An array that randomize() leaves unchanged, through its argument list or rand_mode(0),
  // takes part with its current values
  task automatic test_frozen();
    ArgList a = new;
    ModeOff m = new;
    int ok;
    foreach (a.arr[i]) a.arr[i] = 3'(i);
    foreach (m.fr[i]) m.fr[i] = 3'(i + 2);
    m.fr.rand_mode(0);
    repeat (10) begin
      ok = a.randomize(xa);
      `checkd(ok, 1);
      `checkd(a.xa[0], 7);
      ok = m.randomize();
      `checkd(ok, 1);
      `checkd(m.ya[0] + m.ya[1], 1);
    end
  endtask

  initial begin
    test_fixed();
    test_inline();
    test_cond();
    test_queue();
    test_hidden();
    test_frozen();
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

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
    bit en = 1;
    constraint c {if (en) unique {a, s};}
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
  endtask

  initial begin
    test_fixed();
    test_inline();
    test_cond();
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

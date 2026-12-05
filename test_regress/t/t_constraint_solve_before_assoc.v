// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkh(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got='h%x exp='h%x\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0)
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0)
// verilog_format: on

class Assoc;
  rand int unsigned m[int];
  rand int unsigned s;
  function new;
    m[123] = 1;
    m[456] = 1;
  endfunction
  constraint c {
    solve m before s;
    m[123] == 2;
    m[456] == 3;
    s == 1;
  }
endclass

class Assoc2;
  rand int unsigned m[string];
  rand int unsigned s;
  function new;
    m["abc"] = 1;
    m["def"] = 1;
  endfunction
  constraint c {
    solve m before s;
    m["abc"] == 2;
    m["def"] == 3;
    s == 1;
  }
endclass

// Solve-before lists that order only associative array sizes are legal under a condition
class AssocInIf;
  bit c = 1;
  rand int unsigned m[int];
  rand int unsigned n[string];
  rand bit [3:0] x, y;
  rand bit [3:0] q[$];
  function new;
    m[1] = 1;
    m[2] = 2;
    n["k"] = 3;
  endfunction
  constraint c_if {
    if (c) {
      solve m.size before x;
    }
  }
  constraint c_impl {
    c -> {
      solve x before m.size;
    }
  }
  constraint c_else {
    if (!c) x == 1;
    else {
      solve m.size, n.size before y;
    }
  }
  constraint c_mixed {
    if (c) {
      solve m.size, y before n.size;
      solve q.size before m.size;
    }
  }
  constraint c_vals {
    x == 5;
    y == 6;
    q.size() == 2;
    m[1] == 7;
  }
endclass

module t;
  Assoc o;
  Assoc2 o2;
  AssocInIf oi;
  int randomize_result;
  initial begin
    o = new;
    o2 = new;
    void'(o.randomize());
    `checkd(o.m[123], 2);
    `checkd(o.m[456], 3);
    `checkd(o.s, 1);

    void'(o2.randomize());
    `checkd(o2.m["abc"], 2);
    `checkd(o2.m["def"], 3);
    `checkd(o2.s, 1);

    oi = new;
    randomize_result = oi.randomize();
    `checkd(randomize_result, 1);
    `checkd(oi.x, 5);
    `checkd(oi.y, 6);
    `checkd(oi.q.size(), 2);
    `checkd(oi.m.size(), 2);
    `checkd(oi.m[1], 7);

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

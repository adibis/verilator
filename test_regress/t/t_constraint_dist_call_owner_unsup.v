// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class Inner;
  rand int x;
endclass

class Outer;
  rand Inner m;
  function Inner get();
    return m;
  endfunction
  constraint c {
    get().x dist {
      5 := 9,
      10 := 1
    };
  }
  function new();
    m = new;
  endfunction
endclass

class Override extends Outer;
  rand int y;
  constraint c {y == 3;}
endclass

class Mid;
  rand Inner k;
  function new();
    k = new;
  endfunction
endclass

class Each;
  rand Mid m;
  int q[$];
  function Mid get();
    return m;
  endfunction
  constraint c {
    foreach (q[i]) {
      get().k.x dist {
        5 := 9,
        10 := 1
      };
    }
  }
  function new();
    m = new;
  endfunction
endclass

class Guard;
  rand Inner m;
  rand int r;
  bit en;
  function Inner get();
    return m;
  endfunction
  constraint c {
    if (en) {
      get().x dist {
        5 := 9,
        10 := 1
      };
    } else {
      r == 0;
    }
  }
  function new();
    m = new;
  endfunction
endclass

class Zero;
  rand Inner m;
  function Inner get();
    return m;
  endfunction
  constraint c {
    get().x dist {
      5 := 0,
      10 := 0
    };
  }
  function new();
    m = new;
  endfunction
endclass

module t;
  initial begin
    automatic Outer o = new;
    int randomize_result;
    // randomize() succeeds while the constraint is off
    o.c.constraint_mode(0);
    randomize_result = o.randomize();
    `checkd(randomize_result, 1);
    begin
      // randomize() succeeds when a derived class overrides the constraint
      automatic Override v = new;
      randomize_result = v.randomize();
      `checkd(randomize_result, 1);
      `checkd(v.y, 3);
    end
    begin
      // randomize() succeeds for a foreach with no elements
      automatic Each e = new;
      randomize_result = e.randomize();
      `checkd(randomize_result, 1);
    end
    begin
      // randomize() succeeds with the dist in the branch not taken
      automatic Guard g = new;
      randomize_result = g.randomize();
      `checkd(randomize_result, 1);
      `checkd(g.r, 0);
    end
    begin
      // randomize() succeeds when every weight is zero
      automatic Zero z = new;
      randomize_result = z.randomize();
      `checkd(randomize_result, 1);
    end
    // randomize() with the constraint on reports unsupported
    o.c.constraint_mode(1);
    void'(o.randomize());
  end
endmodule

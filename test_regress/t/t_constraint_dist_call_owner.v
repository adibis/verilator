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
  rand bit [7:0] n;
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

// A rand member of the object a function returns is random, though the returned handle is state
// (IEEE 1800-2023 18.4, 18.5.11)
class Forms;
  rand Inner m;
  bit en_eq;
  bit en_sel;
  bit en_narrow;
  function Inner get();
    return m;
  endfunction
  constraint c_eq {en_eq -> get().x == 7;}
  constraint c_sel {
    en_sel -> get().n[3:0] dist {
      5 := 9,
      10 := 1
    };
  }
  constraint c_narrow {
    en_narrow -> get().n dist {
      5 := 9,
      10 := 1
    };
  }
  function new();
    m = new;
  endfunction
endclass

// A virtual function may return another handle, and an object reached through a non-rand handle
// is not randomized
class VirtBase;
  rand Inner m;
  Inner other;
  virtual function Inner get();
    return m;
  endfunction
  function Inner get_other();
    return other;
  endfunction
  constraint c {get().x == 7;}
  function new();
    m = new;
    other = new;
  endfunction
endclass

class VirtDerived extends VirtBase;
  rand int y;
  virtual function Inner get();
    return other;
  endfunction
  constraint c_y {y == get_other().x;}
endclass

module t;
  initial begin
    Outer o;
    int ok;
    o = new;
    repeat (10) begin
      ok = o.randomize();
      `checkd(ok, 1);
      `checkd(o.m.x inside {5, 10}, 1);
    end
    repeat (10) begin
      ok = o.randomize() with {get().x != 5;};
      `checkd(ok, 1);
      `checkd(o.m.x, 10);
    end
  end

  initial begin
    Forms f;
    int ok;
    f = new;
    f.en_eq = 1;
    repeat (10) begin
      ok = f.randomize();
      `checkd(ok, 1);
      `checkd(f.m.x, 7);
    end
    f.en_eq = 0;
    f.en_sel = 1;
    repeat (10) begin
      ok = f.randomize();
      `checkd(ok, 1);
      `checkd(f.m.n[3:0] inside {5, 10}, 1);
    end
    f.en_sel = 0;
    f.en_narrow = 1;
    repeat (10) begin
      ok = f.randomize();
      `checkd(ok, 1);
      `checkd(f.m.n inside {5, 10}, 1);
    end
  end

  initial begin
    VirtDerived v;
    int ok;
    v = new;
    v.other.x = 7;
    repeat (10) begin
      ok = v.randomize();
      `checkd(ok, 1);
      `checkd(v.y, 7);
      `checkd(v.other.x, 7);
    end
    v.other.x = 5;
    ok = v.randomize();
    `checkd(ok, 0);

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

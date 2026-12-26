// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// A handle that is not randomized reads the members of the object it refers to when the
// constraints are solved: of a randomized object it aliases, else their values

class Item;
  rand bit [6:0] x;
endclass

class Base;
  rand bit [6:0] x;
endclass

class Derived extends Base;
endclass

// Aliases of a rand handle and of an element of a rand array of handles
class Scalar;
  rand Item a;
  Item b;
  constraint c {b.x == 7'd6;}
  function new();
    a = new;
    b = a;
  endfunction
endclass

class Element;
  rand Item arr[2];
  Item b;
  constraint c {b.x == 7'd9;}
  function new();
    foreach (arr[i]) arr[i] = new;
    b = arr[0];
  endfunction
endclass

class Distributed;
  rand Item a;
  Item b;
  rand bit [6:0] y;
  constraint c {
    y dist {[0 : 3] := 1};
    b.x dist {[0 : 3] := 1};
  }
  function new();
    a = new;
    b = a;
  endfunction
endclass

// A base handle to a derived object
class Upcast;
  rand Derived a;
  Base b;
  constraint c {b.x == 7'd5;}
  function new();
    a = new;
    b = a;
  endfunction
endclass

// A handle that aliases nothing randomized
class Separate;
  rand Item a;
  Item b;
  rand bit [6:0] y;
  constraint c {y == b.x;}
  function new();
    a = new;
    b = new;
    b.x = 7'd11;
  endfunction
endclass

// An element of a non-rand associative array of handles
class Keyed;
  rand Item m;
  Item ha[string];
  constraint c {ha["k"].x inside {[10 : 20]};}
  function new();
    m = new;
    ha["k"] = m;
  endfunction
endclass

// A randomize() with clause, called from another class
class Caller;
  function int call(Scalar s);
    return s.randomize() with {b.x == 7'd7;};
  endfunction
endclass

module t;
  initial begin
    automatic Scalar s = new;
    automatic int randomize_result;
    repeat (8) begin
      s.a.x = 7'd3;
      randomize_result = s.randomize();
      `checkd(randomize_result, 1);
      `checkd(s.a.x, 6);
    end
  end

  initial begin
    automatic Element e = new;
    automatic int randomize_result;
    repeat (4) begin
      foreach (e.arr[i]) e.arr[i].x = 7'd1;
      e.b = e.arr[0];
      randomize_result = e.randomize();
      `checkd(randomize_result, 1);
      `checkd(e.arr[0].x, 9);
      foreach (e.arr[i]) e.arr[i].x = 7'd1;
      e.b = e.arr[1];
      randomize_result = e.randomize();
      `checkd(randomize_result, 1);
      `checkd(e.arr[1].x, 9);
    end
  end

  initial begin
    automatic Distributed d = new;
    automatic int randomize_result;
    repeat (8) begin
      d.a.x = 7'd50;
      randomize_result = d.randomize();
      `checkd(randomize_result, 1);
      if (d.a.x > 3 || d.y > 3) `stop;
    end
  end

  initial begin
    automatic Upcast u = new;
    automatic int randomize_result;
    repeat (8) begin
      u.a.x = 7'd3;
      randomize_result = u.randomize();
      `checkd(randomize_result, 1);
      `checkd(u.a.x, 5);
    end
  end

  initial begin
    automatic Separate p = new;
    automatic int randomize_result;
    repeat (8) begin
      randomize_result = p.randomize();
      `checkd(randomize_result, 1);
      `checkd(p.y, 11);
      `checkd(p.b.x, 11);
    end
  end

  initial begin
    automatic Keyed k = new;
    automatic int randomize_result;
    repeat (8) begin
      k.m.x = 7'd30;
      randomize_result = k.randomize();
      `checkd(randomize_result, 1);
      if (k.m.x < 10 || k.m.x > 20) `stop;
    end
  end

  initial begin
    automatic Scalar s = new;
    automatic Caller c = new;
    automatic int randomize_result;
    s.c.constraint_mode(0);
    repeat (8) begin
      s.a.x = 7'd3;
      randomize_result = s.randomize() with {b.x == 7'd8;};
      `checkd(randomize_result, 1);
      `checkd(s.a.x, 8);
      s.a.x = 7'd3;
      randomize_result = c.call(s);
      `checkd(randomize_result, 1);
      `checkd(s.a.x, 7);
      s.a.x = 7'd3;
      randomize_result = s.randomize() with {
        b.x dist {
          [20 : 22] := 1
        };
      };
      `checkd(randomize_result, 1);
      if (s.a.x < 20 || s.a.x > 22) `stop;
    end
  end

  initial begin
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

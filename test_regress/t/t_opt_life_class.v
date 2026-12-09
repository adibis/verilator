// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

typedef struct {
  int a;
  logic [6:0] b;
} in_t;
typedef struct {
  in_t i;
  string s;
} st_t;

class C;
  int v;
  function int writeOther(C o);
    v = 1;
    o.v = 0;
    return v;
  endfunction
  function int readOther(C o);
    int r;
    v = 1;
    r = o.v;
    v = 2;
    return r;
  endfunction
  function int own();
    v = 3;
    return v;
  endfunction
  function bit structNe();
    v = 5;
    return st_t'{i: '{a: v, b: 7'd3}, s: "hi"} != st_t'{i: '{a: 5, b: 7'd3}, s: "hi"};
  endfunction
  function string nullText();
    C o;
    o = null;
    return $sformatf("%p", o);
  endfunction
endclass

module t;
  // Compares of structs holding known values
  initial begin
    int x;
    string q;
    bit e;
    x = 5;
    q = "hi";
    e = st_t'{i: '{a: x, b: 7'd3}, s: q} == st_t'{i: '{a: 5, b: 7'd3}, s: "hi"};
    `checkd(e, 1);
    e = st_t'{i: '{a: x, b: 7'd3}, s: q} != st_t'{i: '{a: 5, b: 7'd3}, s: "hi"};
    `checkd(e, 0);
    e = st_t'{i: '{a: x, b: 7'd3}, s: q} === st_t'{i: '{a: 6, b: 7'd3}, s: "hi"};
    `checkd(e, 0);
    e = st_t'{i: '{a: x, b: 7'd3}, s: q} !== st_t'{i: '{a: 6, b: 7'd3}, s: "hi"};
    `checkd(e, 1);
  end

  // Compare and formatting of known values in methods
  initial begin
    C c;
    bit e;
    c = new;
    e = c.structNe();
    `checkd(e, 0);
    void'(c.nullText());
  end

  initial begin
    C a, b;
    int r;
    a = new;
    b = new;
    r = a.writeOther(a);
    `checkd(r, 0);
    r = a.writeOther(b);
    `checkd(r, 1);
    r = a.readOther(a);
    `checkd(r, 1);
    b.v = 7;
    r = a.readOther(b);
    `checkd(r, 7);
    r = a.own();
    `checkd(r, 3);
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

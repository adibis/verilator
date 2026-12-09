// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2025 Antmicro
// SPDX-License-Identifier: CC0-1.0

class Packet;
  rand real x;
  constraint cons { x + 1.0 > 0.0; }
endclass

class Wildcard;
  rand int w[*];
  constraint c { w[3] == 5; }
endclass

typedef bit [3:0] row_t[3];

class ReversedRows;
  rand bit [3:0] q[$][3];
  rand bit [3:0] d[][2:0];
  rand bit [3:0] x;
  rand bit en;
  bit sel;
  function row_t f(bit [3:0] v);
    row_t r = '{v, v, v};
    return r;
  endfunction
  constraint c { d[0] == q[0]; }
  constraint c_cond { (sel ? d[0] : d[1]) == q[0]; }
  constraint c_if { if (en) d[1] == q[1]; }
  constraint c_impl { en -> q[0] != d[1]; }
  constraint c_func { d[1] == f(x); }
  constraint c_foreach { foreach (d[i]) d[i] != q[i]; }
endclass

module t;
  Packet p;
  Wildcard w;
  ReversedRows r;
  initial begin
    p = new;
    w = new;
    r = new;
    void'(p.randomize());
    void'(w.randomize());
    void'(r.randomize());
  end
endmodule

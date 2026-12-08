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
  rand bit [3:0] r[2][2];
  constraint c { w[3] == 5; r.sum() with (item.sum() with (int'(item))) == 9; }
endclass

class StrKey;
  rand bit [3:0] a[string], b[int];
  int k;
  constraint cb {b.sum() with (int'(item) + k) == 3;}
  constraint c {a.sum() with ((item.index == "bb") ? int'(item) : 0) == k;}
endclass

module t;
  Packet p;
  Wildcard w;
  StrKey s;
  initial begin
    p = new;
    w = new;
    s = new;
    void'(p.randomize());
    void'(w.randomize());
    void'(s.randomize());
  end
endmodule

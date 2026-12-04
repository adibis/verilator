// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

typedef struct packed {
  bit [3:0] f;
  bit g;
} s_t;

class Cls;
  rand bit [3:0] idx[3];
  rand int s;
  bit [14:0] p;
  s_t st[2];
  bit [3:0] r[2];
  constraint c_plus {s == idx.sum() with (int'(p[item + item +: 3]));}
  constraint c_minus {s == idx.sum() with (int'(p[item.index * 3 + 2 -: 3]));}
  // Positions not read from the item
  constraint c_state {s == idx.sum() with (int'(p[r[0] +: 3]));}
  constraint c_inner {s == int'(p[r.sum() with (item) +: 3]);}
  constraint c_member {s == st.sum() with (int'(p[item.f +: 3]));}
endclass

module t;
  Cls obj = new;
  bit [3:0] q[$] = '{3, 1, 6};
  bit [3:0] fx[4] = '{3, 1, 6, 2};
  bit [14:0] v = 15'h1b39;
  int s;
  int ok;

  initial begin
    ok = obj.randomize() with { s == q.sum() with (int'(v[item +: 2])); };
    ok = std::randomize(s) with { s == q.sum() with (int'(v[item.index -: 1])); };
    // The index of a fixed-size array's item
    s = fx.sum() with (int'(v[item.index * 3 +: 3]));
    s = q.sum() with (fx.sum() with (int'(v[item.index + item.index +: 2])));
    s = fx.sum() with (q.sum(y) with (int'(v[item.index * 2 +: 2])));
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2026 Antmicro
// SPDX-License-Identifier: CC0-1.0

module t (
    input logic x_arr[3],
    logic x,
    logic x_arr_2[3],
    output sink,
    output [1:0] o
);
  wire [1:0] arr[1:0];
  assign o = arr | 1;

  initial begin
    sink = x_arr + x;
    sink = x_arr - x;
    sink = x_arr * x;
    sink = x_arr / x;
    sink = x_arr ** x;
    sink = x_arr % x;
    sink = x_arr & x;
    sink = x_arr | x;
    sink = x_arr ^ x;
    sink = x_arr ^~ x;
    sink = x_arr ~^ x;
    sink = x_arr >> x;
    sink = x_arr << x;
    sink = x_arr >>> x;
    sink = x_arr <<< x;
    sink = x_arr && x;
    sink = x_arr || x;
    sink = x_arr -> x;
    sink = x_arr <-> x;
    sink = x_arr < x_arr_2;
    sink = x_arr <= x_arr_2;
    sink = x_arr > x_arr_2;
    sink = x_arr >= x_arr_2;
    sink = x_arr ==? x_arr_2;
    sink = x_arr !=? x_arr_2;

    sink = x + x_arr;
    sink = x - x_arr;
    sink = x * x_arr;
    sink = x / x_arr;
    sink = x ** x_arr;
    sink = x % x_arr;
    sink = x & x_arr;
    sink = x | x_arr;
    sink = x ^ x_arr;
    sink = x ^~ x_arr;
    sink = x ~^ x_arr;
    sink = x >> x_arr;
    sink = x << x_arr;
    sink = x >>> x_arr;
    sink = x <<< x_arr;
    sink = x && x_arr;
    sink = x || x_arr;
    sink = x -> x_arr;
    sink = x <-> x_arr;

    sink = -x_arr;
    sink = ~x_arr;
    sink = !x_arr;
  end

  // A string is allowed as a condition, but not as an operand of a logical operator
  initial begin
    string s;
    bit b;
    b = s && x;
    b = x || s;
    b = s -> x;
    b = x <-> s;
    b = !s;
  end

  // A class handle, an interface or an unpacked aggregate is not a select position
  class Cls;
  endclass
  class ClsSel;
    rand bit [7:0] v;
    Cls h;
    rand bit [2:0] ua[2];
    constraint c {v[h] == 1'b1;}
    constraint c_ua {v[ua] == 1'b1;}
  endclass
  typedef struct {int a;} us_t;
  initial begin
    Cls h;
    virtual ifc vi;
    us_t us;
    int q[$];
    bit [2:0] ua[2];
    bit [7:0] v;
    bit [1:0] b2;
    bit b;
    b = v[h];
    b2 = v[h+:2];
    b = v[vi];
    b = v[us];
    b = v[q];
    b = v[ua];
    b2 = v[ua+:2];
  end
endmodule

interface ifc;
endinterface

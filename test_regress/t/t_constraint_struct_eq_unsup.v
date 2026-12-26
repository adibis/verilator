// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// Unpacked structs compared whole in a constraint, where they are not compared member by member:
// a member that is an array, an operand that is not a variable or an element of one, and an
// element of a queue whose size is solved

typedef struct {
  rand bit [3:0] arr[2];
  rand bit [3:0] b;
} arr_t;

typedef struct {
  rand bit [3:0] a;
  rand bit [3:0] b;
} pair_t;

class Cls;
  rand arr_t s;
  arr_t target;
  rand pair_t p;
  pair_t t1, t2;
  rand bit sel;
  rand pair_t sq[$];

  constraint c_array_member {s == target;}
  constraint c_cond {p == (sel ? t1 : t2);}
  constraint c_sized {
    sq.size() == 2;
    sq[0] == t1;
  }
endclass

module t;
  initial begin
    automatic Cls c = new;
    void'(c.randomize());
  end
endmodule

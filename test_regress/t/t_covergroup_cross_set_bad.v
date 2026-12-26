// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// Value tuples of cross bin set expressions (IEEE 1800-2023 19.6.1.4): each has a value of each
// cross item, and other forms are unsupported

module t;
  bit a, b;
  bit value;

  covergroup cg;
    cp_a: coverpoint a;
    cp_b: coverpoint b;
    cx: cross cp_a, cp_b{
      bins short = '{'{1}};
      bins long = '{'{1, 0}, '{1, 0, 1}};
      bins keyed = '{'{cp_a: 1, cp_b: 0}};
      bins nonconstant = '{'{value, 0}};
    }
  endgroup

  cg cov = new;
  initial $finish;
endmodule

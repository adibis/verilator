// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain, for
// any use, without warranty, 2025 by Wilson Snyder.
// SPDX-FileCopyrightText: 2025 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// Test: single-step transitions and invalid or unsupported repetitions

module t;
  logic [3:0] cp_expr;
  logic flag;

  covergroup cg;
    cp1: coverpoint cp_expr {
      bins t_double = (1, 2);  // Error: requires at least two values
      bins t_repeat = (1 [* 1]);  // Error: requires at least two values
      bins t_zero = (1 [* 0] => 2);  // Unsupported: count of 0
      bins t_down = (1 [-> 3: 2] => 2);  // Unsupported: descending range
      bins t_xcount = (1 [-> 'x] => 2);  // Unsupported: four-state count
      bins t_var = (1 [= cp_expr] => 2);  // Error: count must be constant
      bins t_goto[] = (1 [-> 2] => 2);  // Error: unbounded length in an array of bins
      bins t_range[] = (1 [* 2: 3] => 2);  // Error: varying length in an array of bins
      bins t_fixed[] = (1 [* 2] => 2);  // Unsupported in an array of bins
      bins t_many = (1 [-> 1000000000] => 2);  // Unsupported: matched by too many states
    }
    cp_flag: coverpoint flag;
    // Bins with an error give no last transition value for cross selection.
    cx: cross cp1, cp_flag {
      bins selected = binsof (cp1) intersect {1};
    }
  endgroup

  cg cg_inst = new;
  initial $finish;
endmodule

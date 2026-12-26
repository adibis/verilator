// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// An array of transition bins that is one bin, reporting its sequences as one bin does

module t;
  logic [3:0] value;
  int size_var;

  covergroup cg;
    cp: coverpoint value {
      // Warning (COVERIGN): more transitions than --coverage-max-bins of 3
      bins over_limit[] = (1, 2 => 3, 4);
      // Error: a value that is not a constant (IEEE 1800-2023 19.5)
      bins non_constant[] = (1 => size_var);
      // Warning (COVERIGN) and error: a sequence of only an unsupported repetition
      bins repetition[] = (1 [* 2]);
    }
  endgroup

  cg cg_inst = new;
  initial $finish;
endmodule

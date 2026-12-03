// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

module t;
  typedef int da_t[];
  typedef bit [3:0] q_t[$];
  typedef struct {
    string s;
    int i;
  } ss_t;

  string s[];
  int dd[][];
  ss_t ss[$];
  int x;

  initial begin
    x = $bits(da_t);
    x = $bits(q_t);
    x = $bits(s);
    x = $bits(dd);
    x = $bits(ss);
  end
endmodule

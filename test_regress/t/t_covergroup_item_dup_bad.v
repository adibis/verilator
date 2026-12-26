// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// Coverpoints and crosses of a covergroup may not share a name (IEEE 1800-2023 19.5)

module t;
  int a, b;
  covergroup cg;
    c1: coverpoint a;
    c1: coverpoint b;  // <--- Bad: duplicate name
    coverpoint a;
    a: coverpoint b;  // <--- Bad: duplicate of the name of 'coverpoint a'
    x: cross c1, a;
    x: cross a, c1;  // <--- Bad: duplicate name
    c1: cross a, c1;  // <--- Bad: duplicate name of a coverpoint
  endgroup
  cg inst = new;
  initial $finish;
endmodule

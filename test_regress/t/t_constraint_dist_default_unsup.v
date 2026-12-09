// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

typedef enum logic [1:0] {EA = 2'b00, EX = 2'b1x} ex_t;

class Cls;
  rand ex_t e;
  rand bit signed [3:0] s;
  rand bit [3:0] x;
  int cnt;
  function bit [3:0] next();
    return 4'(++cnt);
  endfunction
  constraint c_enum {e dist {EA := 1, default :/ 1};}
  constraint c_signed {s dist {-1 := 1, default :/ 1};}
  constraint c_impure {x dist {next() := 1, default :/ 1};}
endclass

module t;
  logic [3:0] y;
  assert property (@(posedge y[0]) y dist {1 := 1, default :/ 1});
endmodule

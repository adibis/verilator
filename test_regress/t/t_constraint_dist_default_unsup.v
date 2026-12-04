// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class Cls;
  rand bit [3:0] x;
  int cnt;
  function bit [3:0] next();
    ++cnt;
    return 4'd3;
  endfunction
  constraint c_impure {x dist {next() := 1, default :/ 1};}
endclass

module t (
    input clk
);
  logic [3:0] y;
  assert property (@(posedge clk) y dist {1 := 1, default :/ 1});

  initial begin
    Cls obj;
    bit [3:0] z;
    int ok;
    obj = new;
    ok = obj.randomize() with {x dist {5 := 1, default :/ 1};};
    ok = std::randomize(z) with {z dist {[0 : 1] :/ 3, default :/ 1};};
  end
endmodule

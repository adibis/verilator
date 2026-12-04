// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class Cls;
  rand bit [3:0] w;
  bit [3:0] lim;
  rand bit [64:0] wide;
  constraint c_state {w dist {lim := 1, default :/ 1};}
  constraint c_wide {wide dist {[0 : 3] :/ 1, default :/ 1};}
endclass

module t;
  initial begin
    Cls obj;
    int ok;
    obj = new;
    ok = obj.randomize();
  end
endmodule

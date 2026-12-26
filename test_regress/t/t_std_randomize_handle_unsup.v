// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class Obj;
  rand bit [6:0] x;
endclass

module t;
  initial begin
    Obj h;
    Obj ha[2];
    Obj hq[$];
    int ok;
    ok = std::randomize(h) with {h.x == 3;};
    ok = std::randomize(ha) with {ha[0].x == 1;};
    ok = std::randomize(hq) with {hq.size() == 2;};
    $finish;
  end
endmodule

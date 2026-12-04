// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

module t;
  int v = 3;
  const int c = 2;
  function int lim();
    return v;
  endfunction
  initial begin
    int q[$:lim()];
    int r[$:v];
    int s[$:c + 1];
    q.push_back(1);
    r.push_back(1);
    s.push_back(1);
  end
endmodule

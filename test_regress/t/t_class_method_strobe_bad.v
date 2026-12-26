// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

class Item;
  function void monitor_automatic(int a);
    automatic int l = a;
    $monitor("%0d %0d", a, l);
  endfunction
endclass

module t;
  initial begin
    automatic Item it = new;
    it.monitor_automatic(1);
  end
endmodule

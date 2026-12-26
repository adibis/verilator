// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class Item;
  rand int x;
endclass

class Holder;
  Item items[string];
  function Holder self();
    return this;
  endfunction
  constraint c {self().items["k"].x dist {[10 : 20] := 1};}
endclass

module t;
  initial begin
    automatic Holder h = new;
    void'(h.randomize());
  end
endmodule

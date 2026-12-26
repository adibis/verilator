// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2022 Krzysztof Boronski
// SPDX-License-Identifier: CC0-1.0

int i = 0;

function int postincrement_i;
  return i++;
endfunction

module t;
  bit clk;
  bus_if buses[2] (.clk);
  virtual bus_if vifs[2];

  initial begin
    vifs[0] = buses[0];
    vifs[1] = buses[1];
    // The interface is evaluated again to note the synchronous drive
    vifs[postincrement_i()].cb.w <= 1;
  end

  class Item;
    rand int x;
  endclass

  // The violation check of a unique if copies a condition that calls randomize()
  initial begin
    automatic Item it = new;
    int r;
    unique if (it.randomize(x) == 1) r = 1;
    else if (it.x > 5) r = 2;
    unique if ((it.randomize(x) with {x > 1;}) != 0) r = 1;
    else r = 2;
    unique if ((it.randomize() with {x > 1;}) != 0) r = 1;
    else r = 2;
  end
endmodule

interface bus_if (
    input bit clk
);
  bit w;
  clocking cb @(posedge clk);
    output w;
  endclocking
endinterface

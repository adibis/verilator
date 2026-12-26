// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain, for
// any use, without warranty, 2026 by Verilator Authors.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

typedef struct {rand bit values[];} Element;

class Container;
  rand Element elements[];
endclass

class Arrays;
  rand int fixed[3:1];
  rand int assoc[int];
  rand int wild[*];
  rand int queue[$];
  function new();
    assoc[2] = 0;
    wild[3] = 0;
    queue.push_back(0);
  endfunction
endclass

module t;
  initial begin
    automatic Container object = new;
    void'(object.randomize());
    begin
      automatic Arrays arrays = new;
      if (arrays.randomize() != 1) $stop;
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

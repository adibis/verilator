// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

typedef struct {rand bit [6:0] x;} pair_t;

class Cls;
  rand int idx;
  rand pair_t sq[$];
  rand bit [6:0] probe;
  constraint c {probe == sq[idx].x;}
endclass

module t;
  function automatic void never_called(Cls c);
    void'(c.randomize());
  endfunction
  function automatic void never_called_std();
    int idx;
    bit [6:0] probe;
    pair_t st[$];
    st = '{'{7'd1}, '{7'd2}};
    void'(std::randomize(idx, probe) with {probe == st[idx].x;});
  endfunction
  initial begin
    if (0) never_called(null);
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class Pair;
  rand int x;
  rand int y;
endclass

module t;
  bit go;
  initial begin
    automatic Pair p = new;
    automatic int y_mode = -1;
    automatic int n = 0;
    fork
      wait (go && p.randomize(x) != 0);
      begin
        // While the wait blocks, other code sees the modes of the user
        #1 y_mode = p.y.rand_mode();
        go = 1;
      end
    join
    `checkd(y_mode, 1);
    `checkd(p.x.rand_mode(), 1);
    `checkd(p.y.rand_mode(), 1);
    // So it does during an intra-assignment delay
    y_mode = -1;
    fork
      n = #2 p.randomize(x);
      #1 y_mode = p.y.rand_mode();
    join
    `checkd(n, 1);
    `checkd(y_mode, 1);
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

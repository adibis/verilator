// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// Test that each condition of a unique if and each item of a unique case is evaluated once
// per execution when one has a side effect, also when the check reports a violation

module t (
    input clk
);

  int cyc = 1;
  int ncalls = 0;
  int i, j, k, l, m;

  function automatic bit counted(input bit v);
    ++ncalls;
    return v;
  endfunction

  class Draw;
    rand bit [6:0] x;
    int npost = 0;
    function void post_randomize();
      ++npost;
    endfunction
  endclass
  Draw draw = new;

  function automatic bit drawn();
    return draw.randomize() == 1;
  endfunction

  int nbound = 0;
  function automatic int bound(input int v);
    ++nbound;
    return v;
  endfunction

  always @(posedge clk) begin
    cyc <= cyc + 1;

    unique if (cyc < 3) i <= 17;
    else if (counted(cyc >= 3)) i <= 19;

    unique case (1'b1)
      cyc < 3: j <= 17;
      counted(cyc >= 3): j <= 19;
    endcase

    unique0 if (!drawn()) k <= 17;
    else if (draw.x > 7'd100) k <= 19;

    // Both true when cyc is 5, none true when cyc is even
    unique if (counted(cyc == 5)) l <= 17;
    else if (counted(cyc[0])) l <= 19;

    unique case (1'b1)
      counted(cyc == 5): m <= 17;
      counted(cyc[0]): m <= 19;
    endcase

    unique case (cyc) inside
      [1 : bound(4)]: m <= 1;
      [5 : 9]: m <= 2;
    endcase

    if (cyc == 9) begin
      // Two calls by the first two statements and four by the last two in each execution
      `checkd(ncalls, 9 * 6);
      `checkd(draw.npost, 9);
      `checkd(nbound, 9);
      $write("*-* All Finished *-*\n");
      $finish;
    end
  end
endmodule

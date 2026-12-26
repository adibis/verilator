// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

module t (
    input clk
);

  int cyc = 0;
  logic [1:0] v = 0;
  int n_fail = 0;
  int n_assume_fail = 0;
  int n_dist = 0;
  int n_inside = 0;

  default clocking cb @(posedge clk);
  endclocking

  // An assertion, an assumption or a cover ignores the weights, so a value of zero weight is in
  // the set
  ap_dist :
  assert property (v dist {
    2'd0 := 0,
    [2'd1 : 2'd3] :/ 1
  })
  else n_fail++;
  as_dist :
  assume property (v dist {
    2'd0 := 0,
    [2'd1 : 2'd3] :/ 1
  })
  else n_assume_fail++;
  cp_dist :
  cover property (v dist {
    2'd0 := 0,
    2'd3 := 1
  })
    n_dist++;
  cp_inside :
  cover property (v inside {2'd0, 2'd3}) n_inside++;

  always @(posedge clk) begin
    cyc <= cyc + 1;
    v <= v + 2'd1;
    if (cyc == 19) begin
      $write("*-* All Finished *-*\n");
      $finish;
    end
  end

  final begin
    `checkd(n_fail, 0);
    `checkd(n_assume_fail, 0);
    `checkd(n_dist, n_inside);
    `checkd(n_dist, 10);
  end
endmodule

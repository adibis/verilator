// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// $coverage_control resets the counts of every bin, so no bin is covered until it is hit
// again (IEEE 1800-2023 19.11)

// verilog_format: off
`define stop $stop
`define checkr(gotv,expv) do if ((gotv) != (expv)) begin $write("%%Error: %s:%0d:  got=%f exp=%f\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

module t;
  bit [1:0] a;
  bit [1:0] b;

  covergroup cg;
    cp_a: coverpoint a;
    cp_b: coverpoint b;
    x: cross cp_a, cp_b;
    y: cross cp_a, cp_b {
      bins lo = binsof(cp_a) intersect {0};
    }
  endgroup

  cg g = new;

  initial begin
    for (int i = 0; i < 16; ++i) begin
      {b, a} = i[3:0];
      g.sample();
    end
    `checkr(g.get_inst_coverage(), 100.0);

    if ($coverage_control(`SV_COV_RESET, `SV_COV_ALL, `SV_COV_HIER, $root) != `SV_COV_OK) `stop;
    `checkr(g.cp_a.get_inst_coverage(), 0.0);
    `checkr(g.x.get_inst_coverage(), 0.0);
    `checkr(g.y.get_inst_coverage(), 0.0);
    `checkr(g.get_inst_coverage(), 0.0);
    `checkr(cg::get_coverage(), 0.0);

    // An explicit cross bin and automatic cross bins, hit after the reset
    a = 0;
    b = 3;
    g.sample();
    a = 1;
    b = 2;
    g.sample();
    `checkr(g.cp_a.get_inst_coverage(), 50.0);
    `checkr(g.x.get_inst_coverage(), 12.5);  // 2 of 16
    `checkr(g.y.get_inst_coverage(), 100.0 * 2 / 13);  // 'lo' and 1 of 12 automatic bins

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

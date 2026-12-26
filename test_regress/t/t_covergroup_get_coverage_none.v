// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// $get_coverage() is 100.0 in a design without covergroup instances (IEEE 1800-2023 19.11)

// verilog_format: off
`define stop $stop
`define checkr(gotv,expv) do if ((gotv) != (expv)) begin $write("%%Error: %s:%0d:  got=%f exp=%f\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

module t;
  bit a;

  covergroup cg;
    cpa: coverpoint a;
  endgroup

  initial begin
    `checkr($get_coverage(), 100.0);
    // The type's coverage, without an instance, adds none
    `checkr(cg::get_coverage(), 0.0);
    `checkr($get_coverage(), 100.0);
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

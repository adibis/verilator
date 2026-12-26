// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// $set_coverage_db_name names the file the coverage is saved into at the end of the run
// (IEEE 1800-2023 19.9)

module t;
  int v;
  covergroup cg;
    cp: coverpoint v {
      bins one = {1};
    }
  endgroup
  cg g = new;

  initial begin
    $set_coverage_db_name(`DB_NAME);
    v = 1;
    g.sample();
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

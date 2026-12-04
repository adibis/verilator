// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2025 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

module t;

  logic [7:0] smaller;
  logic [15:0] bigger;
  typedef logic [15:0] bigger_t;

  initial begin
    smaller = 8'hfa;
    bigger = bigger_t'(signed'(smaller));
    if (bigger != 16'hfffa) $stop;

    // Sign extension replicates an X or Z sign bit
    if (8'(4'sbx1z0) !== 8'bxxxx_x1z0) $stop;
    if (8'(4'sbz001) !== 8'bzzzz_z001) $stop;
    if (70'(4'sbx001) !== {{67{1'bx}}, 3'b001}) $stop;
    if (bigger_t'(4'sbz001) !== 16'bzzzz_zzzz_zzzz_z001) $stop;

    $write("*-* All Finished *-*\n");
    $finish;
  end

endmodule

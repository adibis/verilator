// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

module t;
  int n;
  initial begin
    for (int i = 0; i < 2; ++i) begin
      randsequence(main)
        main : skip;
        skip : { if (i == 0) continue; ++n; };
      endsequence
    end
  end
endmodule

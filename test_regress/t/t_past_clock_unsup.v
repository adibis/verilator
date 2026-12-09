// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

module t (
    input d,
    input clk
);

  always @(posedge clk) begin
    if ($past($past(d), 1, , @(posedge clk))) $stop;  // Unsup
    if ($past($rose(d), 1, , @(posedge clk))) $stop;  // Unsup
    if ($past($fell(d), 1, , @(posedge clk))) $stop;  // Unsup
    if ($past($stable(d), 1, , @(posedge clk))) $stop;  // Unsup
  end

  class C;
    function bit get();
      return $past(t.d, 1, , @(posedge t.clk));  // Unsup
    endfunction
  endclass
endmodule

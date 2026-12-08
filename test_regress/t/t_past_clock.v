// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkh(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0x exp=%0x\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

module t;
  bit clk = 0;
  bit clk2 = 0;
  int cyc = 0;
  bit [6:0] d = 7'h11;

  always #5 clk = ~clk;
  always #7 clk2 = ~clk2;

  always @(posedge clk) begin
    cyc <= cyc + 1;
    d <= d * 7'd5 + 7'd3;
    if (cyc == 40) begin
      $write("*-* All Finished *-*\n");
      $finish;
    end
  end

  // Expected history sampled on each clocking event
  bit [6:0] h1 = 7'h11, h2 = 7'h11, h3 = 7'h11;
  bit [6:0] g1 = 7'h11, g2 = 7'h11, g3 = 7'h11;
  bit [6:0] n1 = 7'h11;
  bit [6:0] e1 = 7'h11;
  always @(posedge clk) {h3, h2, h1} <= {h2, h1, d};
  always @(posedge clk2) {g3, g2, g1} <= {g2, g1, d};
  always @(negedge clk) n1 <= d;
  always @(clk2) e1 <= d;

  // Test: explicit clock different from the procedure's clock, also in a function
  function automatic logic [6:0] past_g1();
    return $past(d, 1, , @(posedge clk2));
  endfunction
  int diffs = 0;
  always @(posedge clk) begin
    `checkh(past_g1(), g1);
    `checkh($past(d, 1, , @(posedge clk2)), g1);
    `checkh($past(d, 2, , @(posedge clk2)), g2);
    `checkh($past(d, 3, , @(posedge clk2)), g3);
    `checkh($past(d, , , @(posedge clk2)), g1);
    `checkh($past(d, 1, , @(negedge clk)), n1);
    `checkh($past(d, 1, , @(clk2)), e1);
    if (g1 != h1) ++diffs;
  end

  // Test: explicit clock equal to the procedure's clock
  always @(posedge clk) begin
    `checkh($past(d, 1, , @(posedge clk)), h1);
    `checkh($past(d, 2, , @(posedge clk)), h2);
    `checkh($past(d, 3, , @(posedge clk)), h3);
    `checkh($past(d, 3, , @(posedge clk)), $past(d, 3));
  end

  // Test: continuous assignment
  wire [6:0] pg2 = $past(d, 2, , @(posedge clk2));
  wire [6:0] ph1 = $past(d, 1, , @(posedge clk));
  always @(posedge clk) begin
    `checkh(pg2, g2);
    `checkh(ph1, h1);
  end

  // Test: concurrent assertions
  int passes = 0;
  assert property (@(posedge clk) $past(d, 1, , @(posedge clk2)) == g1) ++passes;
  else `stop;
  assert property (@(posedge clk) $past(d, 3, , @(posedge clk2)) == g3) ++passes;
  else `stop;
  assert property (@(posedge clk) $past(d, 2, , @(posedge clk)) == $past(d, 2)) ++passes;
  else `stop;
  assert property (@(posedge clk2) $past(d, 1, , @(posedge clk)) == h1) ++passes;
  else `stop;
  assert property (@(posedge clk2) $past(d, 1, , @(posedge clk2)) == g1) ++passes;
  else `stop;

  final begin
    `checkh(diffs > 10, 1'b1);
    `checkh(passes > 100, 1'b1);
  end
endmodule

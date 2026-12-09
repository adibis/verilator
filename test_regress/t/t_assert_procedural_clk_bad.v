// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2023 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

module t (
    input clk
);

  integer cyc;
  initial cyc = 1;
  wire [7:0] cyc_copy = cyc[7:0];

  always @(posedge clk) begin
    if (cyc != 0) begin
      cyc <= cyc + 1;
      if (cyc == 9) begin
        assume property (@(posedge clk) cyc == 9);
        assume property (@(negedge clk) cyc == 9);
      end
      if (cyc == 10) begin
        $write("*-* All Finished *-*\n");
        $finish;
      end
    end
  end

  always @(posedge clk or negedge clk) begin
    assume property (@(posedge clk) cyc != 0);
  end

  always @(posedge clk) begin
    assume property (@(posedge clk or negedge clk) cyc != 0);
  end

  always @(posedge clk) begin
    @(negedge clk);
    assume property (@(posedge clk) cyc != 0);
  end

  task automatic wait_neg;
    @(negedge clk);
  endtask
  always @(posedge clk) begin
    wait_neg();
    assume property (@(posedge clk) cyc != 0);
  end

  property p_delayed;
    @(posedge clk) cyc != 0 |-> ##1 cyc != 1;
  endproperty
  property p_always;
    @(posedge clk) always cyc != 0;
  endproperty
  always @(posedge clk) begin
    assume property (p_delayed);
    assume property (@(posedge clk) cyc != 0 |=> cyc != 1);
    assume property (@(posedge clk) always cyc != 0);
    assume property (@(posedge clk) cyc != 0 |-> always cyc != 0);
    assume property (p_always);
  end

endmodule

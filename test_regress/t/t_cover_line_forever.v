// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// A block that enters a loop that never ends counts each time it runs

module t;
  bit clk;
  int cyc;
  int total;

  initial begin  // CHECK_COVER(0,"t","block",1)
    clk = 0;
    forever #5 clk = ~clk;
  end

  task automatic watch(input int step);  // CHECK_COVER(0,"t","block",2)
    if (step > 0) begin  // CHECK_COVER(0,"t","if",2)
      forever @(posedge clk) total += step;
    end
  endtask

  // A loop that never ends in a forked process ends only that process
  initial begin  // CHECK_COVER(0,"t","block",1)
    fork
      watch(1);
      watch(2);
      forever @(posedge clk) cyc += 1;
    join_none
  end

  // A loop that a break leaves ends
  initial begin  // CHECK_COVER(0,"t","block",1)
    int k;
    k = 0;
    forever begin
      @(posedge clk);
      k += 1;
      if (k == 3) break;
    end
  end

  initial begin
    #100;
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

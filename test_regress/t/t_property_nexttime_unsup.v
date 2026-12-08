// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

module t;
  bit clk = 0;
  initial forever #1 clk = ~clk;

  bit a, b;

  // nexttime beside an unbounded s_eventually, or under a bounded one
  assert property (@(posedge clk) nexttime s_eventually b);
  assert property (@(posedge clk) (nexttime b) and (s_eventually a));
  assert property (@(posedge clk) if (a) nexttime b else s_eventually [1:$] a);
  assert property (@(posedge clk) s_eventually [1:2] nexttime b);
  // nexttime under not, an abort, or, implies, iff, or an inferred procedural clock
  assert property (@(posedge clk) if (a) b else not nexttime b);
  assert property (@(posedge clk) not (a |-> nexttime b));
  assert property (@(posedge clk) sync_reject_on (a) nexttime [1] b);
  assert property (@(posedge clk) reject_on (a) nexttime b);
  assert property (@(posedge clk) a or (nexttime [2] b));
  assert property (@(posedge clk) a implies nexttime b);
  assert property (@(posedge clk) a iff nexttime b);
  assert property (@(posedge clk) a iff nexttime [1] b);
  always @(posedge clk) if (a) assert property (nexttime b);
  always @(posedge clk) if (a) assert property (nexttime [2] b);
  // nexttime outside a property position, as a followed-by consequent, or with a large count
  assert property (@(posedge clk) (nexttime a) |-> b);
  assert property (@(posedge clk) (nexttime a) ##1 b);
  assert property (@(posedge clk) a #=# nexttime b);
  assert property (@(posedge clk) nexttime [257] b);
  assert property (@(posedge clk) nexttime [33'h1_0000_0000] b);

endmodule

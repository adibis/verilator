// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

module t (
    input clk
);

  logic a, b, c;

  default clocking cb @(posedge clk);
  endclocking

  // cover sequence (IEEE 1800-2023 16.14.3) counts every end-of-match. The
  // following forms put a sub-sequence where only its final end is forwarded,
  // so they are ignored (COVERIGN) rather than under-counted.

  // Sequence operand of 'or' (ranged cycle delay).
  cover sequence ((a ##[1:3] b) or 1'b0);

  // Sequence operand of 'or' (consecutive repetition).
  cover sequence ((a [* 1: 3]) or 1'b0);

  // Ranged cycle delay before a sequence of variable length.
  cover sequence (a ##[1:2] (b ##[1:2] c));

  // Ranges beside another part of variable length, or before a repetition.
  cover sequence (a ##[1:300] (b ##[1:2] c));
  cover sequence ((a ##[1:300] b) ##[1:2] c);
  cover sequence ((a ##[1:2] b) ##[1:2] c);
  cover sequence (a ##[1:2] b [*2]);

  // Goto repetition coalesces multiple live attempts into one NFA state.
  cover sequence (a [-> 2]);
  cover sequence (a [-> 2: 3]);

  // Simultaneous prefix endpoints are not preserved by concatenation.
  cover sequence ((a [*1:2]) ##[1:258] b);
  cover sequence ((a [*1:2]) ##[1:3] b);

  // The first match of each attempt of these sequences is not lowered.
  cover sequence (first_match (a [* 1: 3]));
  cover sequence (first_match (a [+]));
  cover sequence (first_match (a ##1 (b ##[1:2] c)));
  cover sequence (first_match (a ##[1:2] (b ##1 c)));
  cover sequence (first_match ((a [* 1: 2]) ##[1:$] b));

  // A ranged delay under a throughout guard.
  cover sequence (c throughout ((a ##[1:2] b) ##1 c));

endmodule

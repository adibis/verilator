// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

module t (
    input clk
);

  logic [63:0] crc = 64'h5aef0c8dd70a4497;
  logic a, b;
  int cyc = 0;

  int n_imp_no = 0;  // cover property (a |=> b)  -- non-overlapped implication
  int n_imp_ov = 0;  // cover property (a |-> b)  -- overlapped implication
  int n_seq = 0;  // cover property (a ##1 b)  -- identity with |=>
  int n_seq0 = 0;  // cover property (a ##0 b)  -- identity with |->
  int n_strong = 0;  // cover property (strong(a ##1 b))
  int n_weak = 0;  // cover property (weak(a ##1 b))
  int n_bool = 0;  // cover property (a)        -- bare boolean baseline
  int n_named = 0;  // cover property (named pr) -- identity with |=>

  default clocking cb @(posedge clk);
  endclocking

  assign a = crc[0];
  assign b = crc[5];

  property pr;
    a |=> b;
  endproperty

  cp_imp_no :
  cover property (a |=> b) n_imp_no++;
  cp_imp_ov :
  cover property (a |-> b) n_imp_ov++;
  cp_seq :
  cover property (a ##1 b) n_seq++;
  cp_seq0 :
  cover property (a ##0 b) n_seq0++;
  cp_strong :
  cover property (strong (a ##1 b)) n_strong++;
  cp_weak :
  cover property (weak (a ##1 b)) n_weak++;
  cp_bool :
  cover property (a) n_bool++;
  cp_named :
  cover property (pr) n_named++;

  // '(w throughout w) within w' matches as w does, on one tick
  // (IEEE 1800-2023 16.9.9, 16.9.10). With w at cycles 3, 4 and 6, only the attempt at 3
  // matches, at 4 and at 6, and a cover property counts it once (IEEE 1800-2023 16.14.3).
  wire w = cyc == 3 || cyc == 4 || cyc == 6;
  int n_one_tick = 0;
  cover property (w [* 2] ##[0:2] ((w throughout w) within w)) n_one_tick++;
  final `checkd(n_one_tick, 1);

  // 'or' and ##0 of booleans also match on one tick: the attempt at 10 matches at 11 and 12.
  wire x = cyc == 10;
  wire v = cyc == 11 || cyc == 12;
  int n_one_tick_or = 0;
  cover property (x ##[1:2] ((v or v) ##0 v)) n_one_tick_or++;
  final `checkd(n_one_tick_or, 1);

  // In an operand of 'and' the attempt at 20 matches once, at 20 (IEEE 1800-2023 16.9.5).
  wire y = cyc == 20;
  int n_one_tick_and = 0;
  cover property (y and(y ##[0:1] (y throughout y))) n_one_tick_and++;
  final `checkd(n_one_tick_and, 1);

  always @(posedge clk) begin
    cyc <= cyc + 1;
    crc <= {crc[62:0], crc[63] ^ crc[2] ^ crc[1] ^ crc[0]};
    if (cyc == 99) begin
      $write("*-* All Finished *-*\n");
      $finish;
    end
  end

  final begin
    // A cover of an implication counts only non-vacuous matches (IEEE
    // 1800-2023 16.15.2): the antecedent must match. So it is identical to the
    // corresponding sequence cover, not the vacuous implication value.
    `checkd(n_imp_no, n_seq);  // Other sims: pass, 73
    `checkd(n_imp_ov, n_seq0);  // Other sims: pass, 45
    `checkd(n_strong, n_seq);
    `checkd(n_weak, n_seq);
    // A named-property cover lowers the same implication, so it also counts
    // non-vacuously (regression guard for the property-inlining path).
    `checkd(n_named, n_imp_no);
    `checkd(n_imp_no, 28);
    `checkd(n_imp_ov, 27);  // Other sims: pass, 73
    `checkd(n_seq, 28);  // Other sims: 45, 27
    `checkd(n_seq0, 27);
    `checkd(n_strong, 28);
    `checkd(n_bool, 55);  // Other sims: pass, 25
    `checkd(n_named, 28);  // Other sims: 73, 54, 54
  end

endmodule

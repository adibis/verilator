// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define check_range(gotv,minv,maxv) do if ((gotv) < (minv) || (gotv) > (maxv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d-%0d\n", `__FILE__,`__LINE__, (gotv), (minv), (maxv)); `stop; end while(0);
// verilog_format: on

module t;

  localparam int N = 2000;

  int sequential;
  int a_first;

  // Joins of 'A B' and 'C D' that finish one production before starting the other
  task automatic join_counts(real w);
    string s;
    sequential = 0;
    a_first = 0;
    repeat (N) begin
      s = "";
      randsequence(main)
        main: rand join (w) ab cd;
        ab: { s = {s, "A"}; } { s = {s, "B"}; };
        cd: { s = {s, "C"}; } { s = {s, "D"}; };
      endsequence
      if (s == "ABCD" || s == "CDAB") ++sequential;
      if (s[0] == "A") ++a_first;
    end
  endtask

  initial begin
    // A larger weight stays on the current production more often
    join_counts(0.0);
    `check_range(sequential, N / 2 - 100, N / 2 + 100);
    `check_range(a_first, N / 2 - 150, N / 2 + 150);
    join_counts(0.25);
    `check_range(sequential, N * 5 / 8 - 100, N * 5 / 8 + 100);
    `check_range(a_first, N / 2 - 150, N / 2 + 150);
    join_counts(0.5);
    `check_range(sequential, N * 3 / 4 - 100, N * 3 / 4 + 100);
    `check_range(a_first, N / 2 - 150, N / 2 + 150);
    join_counts(0.75);
    `check_range(sequential, N * 7 / 8 - 100, N * 7 / 8 + 100);
    `check_range(a_first, N / 2 - 150, N / 2 + 150);
    join_counts(1.0);
    `checkd(sequential, N);
    `check_range(a_first, N / 2 - 150, N / 2 + 150);
  end

  // Integer weights of 1 and above, and a weight expression above 0.5
  initial begin
    bit [64:0] wide;
    int unsigned umax;
    real w;
    string s;
    int seq[4];
    wide = 65'd1;
    umax = 32'hffff_ffff;
    w = 0.25;
    repeat (N) begin
      s = "";
      randsequence(main)
        main: rand join (7) ab cd;
        ab: { s = {s, "A"}; } { s = {s, "B"}; };
        cd: { s = {s, "C"}; } { s = {s, "D"}; };
      endsequence
      if (s == "ABCD" || s == "CDAB") ++seq[0];
      s = "";
      randsequence(main)
        main: rand join (wide) ab cd;
        ab: { s = {s, "A"}; } { s = {s, "B"}; };
        cd: { s = {s, "C"}; } { s = {s, "D"}; };
      endsequence
      if (s == "ABCD" || s == "CDAB") ++seq[1];
      s = "";
      randsequence(main)
        main: rand join (umax) ab cd;
        ab: { s = {s, "A"}; } { s = {s, "B"}; };
        cd: { s = {s, "C"}; } { s = {s, "D"}; };
      endsequence
      if (s == "ABCD" || s == "CDAB") ++seq[2];
      s = "";
      randsequence(main)
        main: rand join (w * 3) ab cd;
        ab: { s = {s, "A"}; } { s = {s, "B"}; };
        cd: { s = {s, "C"}; } { s = {s, "D"}; };
      endsequence
      if (s == "ABCD" || s == "CDAB") ++seq[3];
    end
    `checkd(seq[0], N);
    `checkd(seq[1], N);
    `checkd(seq[2], N);
    `check_range(seq[3], N * 7 / 8 - 100, N * 7 / 8 + 100);

    $write("*-* All Finished *-*\n");
    $finish;
  end

endmodule

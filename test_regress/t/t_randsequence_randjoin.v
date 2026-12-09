// DESCRIPTION: Verilator: Verilog Test module
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of either the GNU Lesser General Public License Version 3
// or the Perl Artistic License Version 2.0.
// SPDX-FileCopyrightText: 2023 Wilson Snyder
// SPDX-License-Identifier: LGPL-3.0-only OR Artistic-2.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define check_range(gotv,minv,maxv) do if ((gotv) < (minv) || (gotv) > (maxv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d-%0d\n", `__FILE__,`__LINE__, (gotv), (minv), (maxv)); `stop; end while(0);
`define check_within_30_percent(gotv,val) `check_range((gotv), (val) * 70 / 100, (val) * 130 / 100)
// verilog_format: on

module t;

  localparam int COUNT = 1000;

  int x;
  int seq;
  int counts[8];

  task prep();
    for (int i = 0; i < COUNT; ++i) counts[i] = 0;
  endtask

  task automatic rule_can_break();
    randsequence(main)
      main: rand join count_1 count_2 := 1 | count_3 := 1 { ++counts[7]; break; };
      count_1: { ++counts[1]; };
      count_2: { ++counts[2]; };
      count_3: { ++counts[3]; };
    endsequence
  endtask

  task automatic join_can_return();
    randsequence(main)
      main: rand join count_4 leave := 1 | count_5 := 1;
      leave: leave_now;
      leave_now: { ++counts[6]; return; };
      count_4: { ++counts[4]; };
      count_5: { ++counts[5]; };
    endsequence
  endtask

  initial begin
    prep();

    // rand join
    x = 0;
    randsequence(main)
      main : rand join first second;
      first : { x = x + 20; };
      second : { x = x - 9; } { x = x - 1; };
    endsequence
    `checkd(x, 10);

    prep();
    for (int i = 0; i < COUNT; ++i) begin
      randsequence(main)
        main: rand join count_1 count_2;
        count_1: { ++counts[1]; };
        count_2: { ++counts[2]; };
      endsequence
    end
    `check_within_30_percent(counts[1], COUNT * 1 / 1);
    `check_within_30_percent(counts[2], COUNT * 1 / 1);

    // rand join weight (TODO weight not tested yet)
    prep();
    for (int i = 0; i < COUNT; ++i) begin
      randsequence(main)
        main: rand join (1.0) count_1 count_2;
        count_1: { ++counts[1]; };
        count_2: { ++counts[2]; };
      endsequence
      randsequence(main)
        main: rand join (0.0) count_3 count_4;
        count_3: { ++counts[3]; };
        count_4: { ++counts[4]; };
      endsequence
    end
    `check_within_30_percent(counts[1], COUNT * 1 / 1);
    `check_within_30_percent(counts[2], COUNT * 1 / 1);
    `check_within_30_percent(counts[3], COUNT * 1 / 1);
    `check_within_30_percent(counts[4], COUNT * 1 / 1);

    // rand join picks one alternative of a production by weight
    prep();
    for (int i = 0; i < COUNT; ++i) begin
      randsequence(main)
        main: rand join alt count_3;
        alt: count_1 := 3 | count_2 := 1 | count_5 := 0;
        count_1: { ++counts[1]; };
        count_2: { ++counts[2]; };
        count_3: { ++counts[3]; };
        count_5: { ++counts[5]; };
      endsequence
    end
    `check_within_30_percent(counts[1], COUNT * 3 / 4);
    `check_within_30_percent(counts[2], COUNT * 1 / 4);
    `checkd(counts[3], COUNT);
    `checkd(counts[5], 0);

    // rand join keeps the order of the picked alternative
    prep();
    for (int i = 0; i < COUNT; ++i) begin
      seq = 0;
      randsequence(main)
        main: rand join alt count_4;
        alt: { seq = seq * 10 + 1; } { seq = seq * 10 + 2; } | { seq = seq * 10 + 3; };
        count_4: { ++counts[4]; };
      endsequence
      if (seq == 12) ++counts[6];
      else if (seq == 3) ++counts[7];
      else `stop;
    end
    `checkd(counts[4], COUNT);
    `check_within_30_percent(counts[6], COUNT * 1 / 2);
    `check_within_30_percent(counts[7], COUNT * 1 / 2);

    // rand join runs the code block of the picked alternative before its productions
    prep();
    for (int i = 0; i < COUNT; ++i) begin
      x = 0;
      randsequence(main)
        main: rand join alt count_3;
        alt: count_1 := 1 { x = 1; } | count_2 := 1 { x = 2; };
        count_1: { if (x == 1) ++counts[1]; };
        count_2: { if (x == 2) ++counts[2]; };
        count_3: { ++counts[3]; };
      endsequence
    end
    `checkd(counts[1] + counts[2], COUNT);
    `check_within_30_percent(counts[1], COUNT * 1 / 2);
    `check_within_30_percent(counts[2], COUNT * 1 / 2);
    `checkd(counts[3], COUNT);

    // rand join runs the code block of the picked alternative once per pick
    prep();
    for (int i = 0; i < COUNT; ++i) begin
      randsequence(main)
        main: rand join alt count_3;
        alt: count_1 := 1 { ++counts[5]; } | count_2 := 3 { ++counts[6]; };
        count_1: { ++counts[1]; };
        count_2: { ++counts[2]; };
        count_3: { ++counts[3]; };
      endsequence
    end
    `check_within_30_percent(counts[1], COUNT * 1 / 4);
    `check_within_30_percent(counts[2], COUNT * 3 / 4);
    `checkd(counts[5], counts[1]);
    `checkd(counts[6], counts[2]);
    `checkd(counts[3], COUNT);

    // rand join of a production twice generates one alternative for each
    prep();
    for (int i = 0; i < COUNT; ++i) begin
      randsequence(main)
        main: rand join alt alt;
        alt: count_1 | repeat (2) count_2 | count_3 := 1 { int k; k = 3; counts[5] += k; };
        count_1: { ++counts[1]; };
        count_2: { ++counts[2]; };
        count_3: { ++counts[3]; };
      endsequence
    end
    `checkd(counts[1] + counts[2] / 2 + counts[3], 2 * COUNT);
    `checkd(counts[5], 3 * counts[3]);

    // rand join runs a production with arguments, a recursive one, one that can return, or one
    // with a loop, once
    prep();
    for (int i = 0; i < COUNT; ++i) begin
      randsequence(main)
        main: rand join arg(1) count_7;
        arg(int k): count_1 := k | count_2 := 1;
        count_1: { ++counts[1]; };
        count_2: { ++counts[2]; };
        count_7: { ++counts[7]; };
      endsequence
      randsequence(main)
        main: rand join recur count_7;
        recur: count_3 | count_4 recur;
        count_3: { ++counts[3]; };
        count_4: { ++counts[4]; };
        count_7: { ++counts[7]; };
      endsequence
      randsequence(main)
        main: rand join leave count_7;
        leave: leave_now | count_6;
        leave_now: { ++counts[5]; return; };
        count_6: { ++counts[6]; };
        count_7: { ++counts[7]; };
      endsequence
      randsequence(main)
        main: rand join loop count_7;
        loop: count_1 | { while (1) begin ++counts[0]; break; end };
        count_1: { ++counts[1]; };
        count_7: { ++counts[7]; };
      endsequence
    end
    `checkd(counts[0] + counts[1] + counts[2], 2 * COUNT);
    `checkd(counts[3], COUNT);
    `checkd(counts[5] + counts[6], COUNT);
    `checkd(counts[7], 4 * COUNT);

    // A rand join rule is picked by its weight among the other rules, and runs its code block
    prep();
    for (int i = 0; i < COUNT; ++i) begin
      randsequence(main)
        main: rand join count_1 count_2 := 1 { ++counts[5]; } | count_3 := 3 | rand join count_4 count_4 := 0;
        count_1: { ++counts[1]; };
        count_2: { ++counts[2]; };
        count_3: { ++counts[3]; };
        count_4: { ++counts[4]; };
      endsequence
    end
    `check_within_30_percent(counts[1], COUNT * 1 / 4);
    `checkd(counts[2], counts[1]);
    `checkd(counts[5], counts[1]);
    `checkd(counts[1] + counts[3], COUNT);
    `checkd(counts[4], 0);

    // The same rules in the other order
    prep();
    for (int i = 0; i < COUNT; ++i) begin
      randsequence(main)
        main: rand join count_4 count_4 := 0 | count_3 := 3 | rand join count_1 count_2 := 1 { ++counts[5]; };
        count_1: { ++counts[1]; };
        count_2: { ++counts[2]; };
        count_3: { ++counts[3]; };
        count_4: { ++counts[4]; };
      endsequence
    end
    `check_within_30_percent(counts[1], COUNT * 1 / 4);
    `checkd(counts[2], counts[1]);
    `checkd(counts[5], counts[1]);
    `checkd(counts[1] + counts[3], COUNT);
    `checkd(counts[4], 0);

    // A return in another rule only leaves that rule's production
    prep();
    for (int i = 0; i < COUNT; ++i) begin
      randsequence(main)
        main: rand join count_1 count_2 := 1 | leave := 1;
        leave: { ++counts[3]; return; };
        count_1: { ++counts[1]; };
        count_2: { ++counts[2]; };
      endsequence
      randsequence(main)
        main: leave := 1 | rand join count_1 count_2 := 1;
        leave: { ++counts[3]; return; };
        count_1: { ++counts[1]; };
        count_2: { ++counts[2]; };
      endsequence
    end
    `check_within_30_percent(counts[1], COUNT);
    `checkd(counts[2], counts[1]);
    `checkd(counts[1] + counts[3], 2 * COUNT);

    // A single rand join rule keeps its weight and code block
    prep();
    for (int i = 0; i < COUNT; ++i) begin
      randsequence(main)
        main: rand join count_1 count_2 := 0;
        count_1: { ++counts[1]; };
        count_2: { ++counts[2]; };
      endsequence
      randsequence(main)
        main: rand join count_3 count_4 := 1 { ++counts[5]; };
        count_3: { ++counts[3]; };
        count_4: { ++counts[4]; };
      endsequence
      randsequence(main)
        main: rand join count_6 count_6 := 1 | { } := 1;
        count_6: { ++counts[6]; };
      endsequence
    end
    `checkd(counts[1] + counts[2], 0);
    `checkd(counts[3], COUNT);
    `checkd(counts[5], COUNT);
    `checkd(counts[6] % 2, 0);

    // Each call runs one rule, also where a production can break or a joined one can return
    prep();
    for (int i = 0; i < COUNT; ++i) begin
      rule_can_break();
      join_can_return();
    end
    `check_within_30_percent(counts[1], COUNT * 1 / 2);
    `checkd(counts[2], counts[1]);
    `checkd(counts[1] + counts[7], COUNT);
    `checkd(counts[5] + counts[6], COUNT);

    // A loop in a rule's code block keeps the rules weighted
    prep();
    for (int i = 0; i < COUNT; ++i) begin
      randsequence(main)
        main: rand join count_1 count_2 := 1 | count_3 := 1 { while (1) begin ++counts[7]; break; end };
        count_1: { ++counts[1]; };
        count_2: { ++counts[2]; };
        count_3: { ++counts[3]; };
      endsequence
    end
    `check_within_30_percent(counts[1], COUNT * 1 / 2);
    `checkd(counts[2], counts[1]);
    `checkd(counts[3], counts[7]);
    `checkd(counts[1] + counts[3], COUNT);

    // Each iteration of a loop runs one rule, also when a rule breaks
    prep();
    for (int i = 0; i < COUNT; ++i) begin
      randsequence(main)
        main: rand join count_1 count_2 := 1 | count_3 := 1 { ++counts[7]; break; };
        count_1: { ++counts[1]; };
        count_2: { ++counts[2]; };
        count_3: { ++counts[3]; };
      endsequence
    end
    `checkd(counts[2], counts[1]);
    `checkd(counts[1] + counts[7], COUNT);

    // A rand join of a production whose rules include a rand join, declared before or after it
    prep();
    for (int i = 0; i < COUNT; ++i) begin
      randsequence(main)
        inner: rand join count_2 count_3 := 1 { ++counts[5]; } | count_4 := 1;
        main: rand join inner count_1;
        count_1: { ++counts[1]; };
        count_2: { ++counts[2]; };
        count_3: { ++counts[3]; };
        count_4: { ++counts[4]; };
      endsequence
      randsequence(main)
        main: rand join later count_1;
        later: count_4 | rand join count_2 count_3;
        count_1: { ++counts[1]; };
        count_2: { ++counts[2]; };
        count_3: { ++counts[3]; };
        count_4: { ++counts[4]; };
      endsequence
    end
    `checkd(counts[1], 2 * COUNT);
    `checkd(counts[3], counts[2]);
    `checkd(counts[2] + counts[4], 2 * COUNT);
    `check_within_30_percent(counts[4], COUNT);
    `check_within_30_percent(counts[5], COUNT / 2);

    // A rand join that is not the first rule
    prep();
    for (int i = 0; i < COUNT; ++i) begin
      randsequence(main)
        main: count_3 := 1 | rand join (0.0) count_1 count_2 := 1;
        count_1: { ++counts[1]; };
        count_2: { ++counts[2]; };
        count_3: { ++counts[3]; };
      endsequence
    end
    `check_within_30_percent(counts[3], COUNT * 1 / 2);
    `checkd(counts[2], counts[1]);
    `checkd(counts[1] + counts[3], COUNT);

    // rand join weight given by an expression
    begin : weight_expr
      real w;
      int one;
      int interleaved[3];
      string s;
      w = 0.25;
      one = 1;
      for (int i = 0; i < COUNT; ++i) begin
        s = "";
        randsequence(main)
          main: rand join (w * 2) jx jy;
          jx: { s = {s, "x"}; } { s = {s, "x"}; };
          jy: { s = {s, "y"}; } { s = {s, "y"}; };
        endsequence
        if (s != "xxyy" && s != "yyxx") ++interleaved[0];
        s = "";
        randsequence(main)
          main: rand join (w - 0.25) jx jy;
          jx: { s = {s, "x"}; } { s = {s, "x"}; };
          jy: { s = {s, "y"}; } { s = {s, "y"}; };
        endsequence
        if (s != "xxyy" && s != "yyxx") ++interleaved[1];
        s = "";
        randsequence(main)
          main: rand join (one - 1) jx jy;
          jx: { s = {s, "x"}; } { s = {s, "x"}; };
          jy: { s = {s, "y"}; } { s = {s, "y"}; };
        endsequence
        if (s != "xxyy" && s != "yyxx") ++interleaved[2];
      end
      `check_within_30_percent(interleaved[0], COUNT / 4);
      `check_within_30_percent(interleaved[1], COUNT / 2);
      `check_within_30_percent(interleaved[2], COUNT / 2);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end

endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

module t;
  bit clk = 0;
  always #5 clk = ~clk;

  int cyc = 0;
  bit [63:0] crc = 64'h5aef0c8d_d70a4497;
  wire a = crc[0];
  wire b = crc[20] | crc[33];
  wire c = crc[41] ^ crc[47];
  bit rst;

  always @(negedge clk) rst <= crc[13:11] == 3'd0;

  always @(posedge clk) begin
    cyc <= cyc + 1;
    crc <= {crc[62:0], crc[63] ^ crc[2] ^ crc[0]};
  end

  // Test: nexttime p checks p at the next tick
  int fail_next = 0, pass_next = 0;
  assert property (@(posedge clk) nexttime b) pass_next++;
  else fail_next++;

  // Test: nexttime [n] p checks p n ticks later; nexttime [0] p is p
  int fail_top[6], pass_top[6], fail_ovl[6], fail_nov[6], fail_dis[6], fail_asm[6], hit_cov[6];
  int fail_once[6], fail_once_cyc[6];
  for (genvar n = 0; n < 6; ++n) begin : g_n
    assert property (@(posedge clk) nexttime [n] b) pass_top[n]++;
    else fail_top[n]++;
    assert property (@(posedge clk) a |-> nexttime [n] b)
    else fail_ovl[n]++;
    assert property (@(posedge clk) a |=> nexttime [n] b)
    else fail_nov[n]++;
    assert property (@(posedge clk) disable iff (rst) a |-> nexttime [n] b)
    else fail_dis[n]++;
    assume property (@(posedge clk) a |-> nexttime [n] b)
    else fail_asm[n]++;
    cover property (@(posedge clk) a |-> nexttime [n] b) hit_cov[n]++;
    assert property (@(posedge clk) cyc == 20 |-> nexttime [n] (cyc != 20 + n))
    else begin
      fail_once[n]++;
      fail_once_cyc[n] = $sampled(cyc);
    end
  end

  // Test: an attempt with fewer than n ticks left before the end does not fail
  int fail_weak = 0;
  assert property (@(posedge clk) nexttime [3] (cyc < 0))
  else fail_weak++;

  // Test: nested and parameterized counts match the hand-written implications
  localparam int N = 2;
  int fail_nest = 0, fail_nest_ref = 0;
  assert property (@(posedge clk) a |-> nexttime nexttime [N] b)
  else fail_nest++;
  assert property (@(posedge clk) a |-> (1'b1 |=> (1'b1 |=> (1'b1 |=> b))))
  else fail_nest_ref++;
  int fail_seq = 0, fail_seq_ref = 0;
  assert property (@(posedge clk) nexttime [N] (b ##1 c))
  else fail_seq++;
  assert property (@(posedge clk) 1'b1 |=> (1'b1 |=> (b ##1 c)))
  else fail_seq_ref++;
  int fail_alw = 0, fail_alw_ref = 0;
  assert property (@(posedge clk) always [0:2] nexttime b)
  else fail_alw++;
  assert property (@(posedge clk) always [1:3] b)
  else fail_alw_ref++;
  property p_count(int k);
    a |-> nexttime [k] b;
  endproperty
  int fail_formal = 0, fail_formal_ref = 0;
  assert property (@(posedge clk) p_count(N + 1))
  else fail_formal++;
  assert property (@(posedge clk) a |-> (1'b1 |=> (1'b1 |=> (1'b1 |=> b))))
  else fail_formal_ref++;

  localparam int exp_fail_top[6] = '{24, 23, 23, 23, 23, 22};
  localparam int exp_pass_top[6] = '{76, 76, 75, 74, 73, 73};
  localparam int exp_fail_ovl[6] = '{12, 12, 10, 12, 13, 11};
  localparam int exp_fail_nov[6] = '{12, 10, 12, 13, 11, 11};
  localparam int exp_fail_dis[6] = '{10, 10, 9, 9, 10, 9};
  localparam int exp_hit_cov[6] = '{37, 37, 38, 36, 35, 37};

  always @(negedge clk) begin
    if (cyc == 100) begin
      `checkd(fail_next, 23);
      `checkd(pass_next, 76);
      `checkd(fail_weak, 97);
      `checkd(fail_nest, fail_nest_ref);
      `checkd(fail_seq, fail_seq_ref);
      `checkd(fail_formal, fail_formal_ref);
      `checkd(fail_alw, fail_alw_ref);
      for (int n = 0; n < 6; ++n) begin
        `checkd(fail_top[n], exp_fail_top[n]);
        `checkd(pass_top[n], exp_pass_top[n]);
        `checkd(fail_ovl[n], exp_fail_ovl[n]);
        `checkd(fail_nov[n], exp_fail_nov[n]);
        `checkd(fail_dis[n], exp_fail_dis[n]);
        `checkd(fail_asm[n], exp_fail_ovl[n]);
        `checkd(hit_cov[n], exp_hit_cov[n]);
        `checkd(fail_once[n], 1);
        `checkd(fail_once_cyc[n], 20 + n);
      end
      $write("*-* All Finished *-*\n");
      $finish;
    end
  end

endmodule

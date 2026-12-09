// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkh(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0x exp=%0x (%s !== %s)\n", `__FILE__,`__LINE__, (gotv), (expv), `"gotv`", `"expv`"); `stop; end while(0);
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// Explicit same-clock assertions count the same as inferred-clock twins

module t;
  bit clk = 0;
  always #5 clk = ~clk;

  int cyc = 0;
  bit [63:0] crc = 64'h5aef0c8d_d70a4497;
  wire a = crc[0];
  wire b = crc[20] | crc[33];
  wire c = crc[41] ^ crc[47];
  wire en = crc[7] | crc[9];

  always @(posedge clk) begin
    cyc <= cyc + 1;
    crc <= {crc[62:0], crc[63] ^ crc[2] ^ crc[0]};
  end

  // Test: if/else enabling conditions
  int fail_if[2], pass_if[2], fail_else[2];
  always @(posedge clk) begin
    if (a) assert property (@(posedge clk) b) pass_if[0]++;
      else fail_if[0]++;
    else assert property (@(posedge clk) c)
      else fail_else[0]++;
  end
  always @(posedge clk) begin
    if (a) assert property (b) pass_if[1]++;
      else fail_if[1]++;
    else assert property (c)
      else fail_else[1]++;
  end

  // Test: case enabling conditions, with assume and cover
  int fail_case0[2], fail_case1[2], hit_case2[2];
  always @(posedge clk) begin
    case (crc[3:2])
      2'd0: assert property (@(posedge clk) a) else fail_case0[0]++;
      2'd1: assume property (@(posedge clk) b) else fail_case1[0]++;
      2'd2: cover property (@(posedge clk) c) hit_case2[0]++;
      default: ;
    endcase
  end
  always @(posedge clk) begin
    case (crc[3:2])
      2'd0: assert property (a) else fail_case0[1]++;
      2'd1: assume property (b) else fail_case1[1]++;
      2'd2: cover property (c) hit_case2[1]++;
      default: ;
    endcase
  end

  // Test: several assertions in one always, on the falling edge
  int fail_neg1[2], fail_neg2[2];
  always @(negedge clk) begin
    assert property (@(negedge clk) a || b) else fail_neg1[0]++;
    if (en) assert property (@(negedge clk) b || c) else fail_neg2[0]++;
  end
  always @(negedge clk) begin
    assert property (a || b) else fail_neg1[1]++;
    if (en) assert property (b || c) else fail_neg2[1]++;
  end

  // Test: event with iff, and always_ff
  int fail_iff[2], fail_ff[2];
  always @(posedge clk iff en) assert property (@(posedge clk iff en) a || c) else fail_iff[0]++;
  always @(posedge clk iff en) assert property (a || c) else fail_iff[1]++;
  always_ff @(posedge clk) if (!en) assert property (@(posedge clk) a ^ b) else fail_ff[0]++;
  always_ff @(posedge clk) if (!en) assert property (a ^ b) else fail_ff[1]++;

  // Test: clock given in the property declaration
  property p_clocked;
    @(posedge clk) a |-> c;
  endproperty
  property p_unclocked;
    a |-> c;
  endproperty
  int fail_decl[2];
  always @(posedge clk) if (en) assert property (p_clocked) else fail_decl[0]++;
  always @(posedge clk) if (en) assert property (p_unclocked) else fail_decl[1]++;

  // Test: an attempt starts only in the cycle that reaches the assertion
  int fail_cyc = 0, fail_cyc_at = 0;
  always @(posedge clk) begin
    if (cyc == 30) assert property (@(posedge clk) cyc != 30)
      else begin
        fail_cyc++;
        fail_cyc_at = $sampled(cyc);
      end
  end

  always @(negedge clk) begin
    if (cyc == 100) begin
      `checkh(crc, 64'h1deee6cde13a8245);
      `checkd(fail_if[0], fail_if[1]);
      `checkd(pass_if[0], pass_if[1]);
      `checkd(fail_else[0], fail_else[1]);
      `checkd(fail_case0[0], fail_case0[1]);
      `checkd(fail_case1[0], fail_case1[1]);
      `checkd(hit_case2[0], hit_case2[1]);
      `checkd(fail_neg1[0], fail_neg1[1]);
      `checkd(fail_neg2[0], fail_neg2[1]);
      `checkd(fail_iff[0], fail_iff[1]);
      `checkd(fail_ff[0], fail_ff[1]);
      `checkd(fail_decl[0], fail_decl[1]);
      `checkd(fail_if[0], 12);
      `checkd(pass_if[0], 37);
      `checkd(fail_else[0], 26);
      `checkd(fail_cyc, 1);
      `checkd(fail_cyc_at, 30);
      $write("*-* All Finished *-*\n");
      $finish;
    end
  end

endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop;
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// Test std::randomize() with queue and dynamic array variables

module t_std_randomize_queue;

  // Queue variables
  bit [7:0] q8[$];
  bit [31:0] q32[$];

  // Dynamic array variables
  bit [7:0] dyn8[];

  int i;

  int side_calls = 0;
  function automatic int side_size();
    ++side_calls;
    void'($urandom_range(0, 9));
    return 3;
  endfunction
  int nested_z;
  function automatic int nested_size();
    void'(std::randomize(nested_z) with { nested_z inside {[1 : 9]}; });
    return 3;
  endfunction

  initial begin
    int randomize_result;

    // Test: std::randomize with queue (no constraints)
    q8 = {8'd0, 8'd0, 8'd0};
    randomize_result = std::randomize(q8);
    `checkd(randomize_result, 1);

    // Test: std::randomize with queue and constraints
    q8 = {8'd0, 8'd0, 8'd0, 8'd0};
    randomize_result = std::randomize(q8) with {
      foreach (q8[j]) q8[j] > 8'd10 && q8[j] < 8'd100;
    };
    `checkd(randomize_result, 1);
    foreach (q8[j]) begin
      if (q8[j] <= 8'd10 || q8[j] >= 8'd100) `stop;
    end

    // Test: std::randomize with 32-bit queue
    q32 = {32'd0, 32'd0, 32'd0};
    randomize_result = std::randomize(q32) with {
      foreach (q32[k]) q32[k] < 32'd1000;
    };
    `checkd(randomize_result, 1);
    foreach (q32[k]) begin
      if (q32[k] >= 32'd1000) `stop;
    end

    // Test: std::randomize with dynamic array
    dyn8 = new[3];
    randomize_result = std::randomize(dyn8) with {
      foreach (dyn8[m]) dyn8[m] inside {[1:50]};
    };
    `checkd(randomize_result, 1);
    foreach (dyn8[m]) begin
      if (dyn8[m] < 1 || dyn8[m] > 50) `stop;
    end

    // Test: Multiple randomizations produce different values
    q8 = {8'd0, 8'd0, 8'd0};
    begin
      automatic int non_zero = 0;
      repeat (5) begin
        randomize_result = std::randomize(q8);
        `checkd(randomize_result, 1);
        foreach (q8[n]) if (q8[n] != 0) non_zero++;
      end
      // With 15 random 8-bit values, expect most non-zero
      if (non_zero < 10) `stop;
    end

    // Test: Size constraints resize a queue and a dynamic array before their elements are solved
    begin
      bit [6:0] qs[$];
      bit [4:0] ds[];
      bit [3:0] x;
      automatic int size = 5;
      automatic int differ = 0;
      ds = new[8];
      repeat (20) begin
        randomize_result = std::randomize(qs, ds, x) with {
          qs.size() == 3;
          size == ds.size();
          soft ds.size() == 5;
          x < 4'd9;
          x <= 4'(q8.size()) + 4'd8;
          foreach (ds[j]) ds[j] > 5'(j);
          unique {ds};
        };
        `checkd(randomize_result, 1);
        `checkd(qs.size(), 3);
        `checkd(ds.size(), 5);
        `checkd(x < 4'd9, 1'b1);
        foreach (ds[j]) begin
          `checkd(ds[j] > 5'(j), 1'b1);
          for (int k = j + 1; k < 5; ++k) `checkd(ds[j] != ds[k], 1'b1);
        end
        if (qs[0] != qs[1] || qs[1] != qs[2]) differ++;
      end
      if (differ < 10) `stop;
    end

    // Test: A bounded queue is resized up to its bound, never past it, with other size constraints
    begin
      localparam int QMAX = 4;
      bit [3:0] bq[$:QMAX - 1];
      bit [3:0] dd[][];
      bq = '{4'd1};
      randomize_result = std::randomize(bq, i) with {
        bq.size() == 4; 4 == bq.size(); i == bq.size(); bq.sum() == 4'd0; q8.size() == 3;
        dd[0].size() == 0;
      };
      `checkd(randomize_result, 1);
      `checkd(bq.size(), 4);
      `checkd(i, 4);
      `checkd(bq.sum(), 4'd0);
      bq = '{4'd1};
      randomize_result = std::randomize(bq) with { bq.size() == 5; };
      `checkd(randomize_result, 0);
      `checkd(bq.size(), 1);
      `checkd(bq[0], 4'd1);
    end
    // Test: Elements read after the resize at constant and foreach indices, also in rows
    begin
      bit [6:0] cq[$];
      bit [4:0] rq[$][4];
      bit [4:0] rd[][3];
      automatic int differ = 0;
      repeat (20) begin
        cq = {};
        randomize_result = std::randomize(cq) with {
          cq.size() == 3;
          cq[2] == 7'h55;
          foreach (cq[j]) if (j < 2) cq[j] < 7'd9;
        };
        `checkd(randomize_result, 1);
        `checkd(cq.size(), 3);
        `checkd(cq[2], 7'h55);
        `checkd(cq[0] < 7'd9 && cq[1] < 7'd9, 1'b1);
        rq = {};
        randomize_result = std::randomize(rq) with {
          rq.size() == 2;
          foreach (rq[j, k]) rq[j][k] > 5'(j + k);
          foreach (rq[j, k]) rq[j][2'(k[1:1])] != 5'd31;
        };
        `checkd(randomize_result, 1);
        `checkd(rq.size(), 2);
        foreach (rq[j, k]) `checkd(rq[j][k] > 5'(j + k), 1'b1);
        rd = new[1];
        randomize_result = std::randomize(rd) with {
          rd.size() == 2;
          foreach (rd[j]) foreach (rd[j][k]) rd[j][k] != 5'd0;
        };
        `checkd(randomize_result, 1);
        `checkd(rd.size(), 2);
        foreach (rd[j, k]) `checkd(rd[j][k] != 5'd0, 1'b1);
        if (rd[0][0] != rd[1][2]) differ++;
      end
      if (differ < 10) `stop;
    end
    // Test: A read that can be out of bounds after the resize returns 0 and keeps the arrays
    begin
      bit [7:0] oq[$];
      bit [7:0] od[][2];
      int idx;
      oq = {};
      randomize_result = std::randomize(oq) with { oq.size() == 1; oq[3] == 8'haa; };
      `checkd(randomize_result, 0);
      `checkd(oq.size(), 0);
      randomize_result = std::randomize(oq, idx) with {
        oq.size() == 1; idx == 3; oq[idx] == 8'haa; q8[idx] == 8'haa; oq[0][idx +: 2] == 2'b11;
        foreach (q8[j]) oq[j] == 8'haa; foreach (od[j, ]) od[j][0] == 8'haa;
      };
      `checkd(randomize_result, 0);
      `checkd(oq.size(), 0);
      od = new[0];
      randomize_result = std::randomize(od, idx) with {
        od.size() == 1;
        idx == 2;
        od[0][idx] == 8'haa;
      };
      `checkd(randomize_result, 0);
      `checkd(od.size(), 0);
      randomize_result = std::randomize(od) with {
        od.size() == 1;
        foreach (od[j, k]) od[k][j] == 8'haa;
      };
      `checkd(randomize_result, 0);
      `checkd(od.size(), 0);
    end

    // Test: An index narrowed by a cast or a bit select into a resized queue
    begin
      bit [7:0] nq[$];
      nq = {};
      randomize_result = std::randomize(nq) with {
        nq.size() == 3;
        foreach (nq[j]) nq[3'(j)] != 8'd13;
      };
      `checkd(nq.size(), randomize_result != 0 ? 3 : 0);
      foreach (nq[j]) `checkd(nq[j] != 8'd13, 1'b1);
      nq = {};
      randomize_result = std::randomize(nq) with {
        nq.size() == 3;
        foreach (nq[j]) nq[j[1:0]] != 8'd13;
      };
      `checkd(nq.size(), randomize_result != 0 ? 3 : 0);
      foreach (nq[j]) `checkd(nq[j] != 8'd13, 1'b1);
    end

    // Test: An enum or a real queue keeps valid elements, resized or not
    begin
      typedef enum bit [2:0] {
        EA = 1,
        EB = 2,
        EE = 5
      } e_t;
      e_t eq[$];
      real req[$];
      eq = {};
      randomize_result = std::randomize(eq) with { eq.size() == 4; };
      `checkd(eq.size(), randomize_result != 0 ? 4 : 0);
      foreach (eq[j]) `checkd(eq[j] inside {EA, EB, EE}, 1'b1);
      randomize_result = std::randomize(req) with { req.size() == 2; };
      `checkd(req.size(), randomize_result != 0 ? 2 : 0);
    end

    // Test: A size given by a function with side effects calls it once per call
    begin
      bit [7:0] fq[$];
      fq = '{8'd1, 8'd2, 8'd3};
      repeat (3) begin
        randomize_result = std::randomize(fq) with {
          fq.size() == side_size();
          foreach (fq[j]) fq[j] < 8'd50;
        };
        `checkd(randomize_result, 1);
      end
      `checkd(side_calls, 3);
      fq = {};
      randomize_result = std::randomize(fq) with { fq.size() == nested_size(); };
      `checkd(fq.size(), randomize_result != 0 ? 3 : 0);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

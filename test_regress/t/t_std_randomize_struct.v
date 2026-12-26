// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop;
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// Test std::randomize() with unpacked struct variables: rand members are drawn, others kept

typedef struct {
  bit [7:0] k;
  rand bit [6:0] r;
  rand bit [14:0] w;
} st_t;

typedef struct {
  rand st_t in;
  bit [3:0] tag;
  rand bit [2:0] a[3];
  rand st_t sub[2];
} outer_t;

module t;
  initial begin
    begin
      automatic st_t s;
      automatic int ok;
      automatic int changed_r = 0;
      automatic int changed_w = 0;
      s.k = 8'd77;
      repeat (20) begin
        automatic bit [6:0] prev_r = s.r;
        automatic bit [14:0] prev_w = s.w;
        ok = std::randomize(s);
        `checkd(ok, 1);
        `checkd(s.k, 8'd77);
        if (s.r != prev_r) changed_r++;
        if (s.w != prev_w) changed_w++;
      end
      if (changed_r < 10 || changed_w < 10) `stop;
      repeat (20) begin
        ok = std::randomize(
            s
        ) with {
          s.r > 7'd100;
          s.w < 15'd50;
        };
        `checkd(ok, 1);
        `checkd(s.k, 8'd77);
        if (s.r <= 7'd100 || s.w >= 15'd50) `stop;
      end
    end
    begin
      automatic outer_t o;
      automatic int ok;
      automatic int changed_in = 0;
      automatic int changed_a = 0;
      automatic int changed_sub = 0;
      o.tag = 4'd9;
      o.in.k = 8'd55;
      o.sub[1].k = 8'd66;
      repeat (20) begin
        automatic bit [6:0] prev_in = o.in.r;
        automatic bit [2:0] prev_a = o.a[2];
        automatic bit [14:0] prev_sub = o.sub[1].w;
        ok = std::randomize(o);
        `checkd(ok, 1);
        `checkd(o.tag, 4'd9);
        `checkd(o.in.k, 8'd55);
        `checkd(o.sub[1].k, 8'd66);
        if (o.in.r != prev_in) changed_in++;
        if (o.a[2] != prev_a) changed_a++;
        if (o.sub[1].w != prev_sub) changed_sub++;
      end
      if (changed_in < 10 || changed_a < 10 || changed_sub < 10) `stop;
    end
    begin
      automatic st_t sarr[3:1];
      automatic st_t sq[$];
      automatic int ok;
      sarr[2].k = 8'd5;
      repeat (20) begin
        ok = std::randomize(
            sarr
        ) with {
          sarr[1].r > 7'd100;
          sarr[3].r < 7'd10;
        };
        `checkd(ok, 1);
        `checkd(sarr[2].k, 8'd5);
        if (sarr[1].r <= 7'd100 || sarr[3].r >= 7'd10) `stop;
      end
      sq.push_back(sarr[2]);
      sq.push_back(sarr[2]);
      ok = std::randomize(sq);
      `checkd(ok, 1);
      `checkd(sq[1].k, 8'd5);
    end
    begin
      automatic st_t s;
      automatic bit [6:0] v;
      automatic int ok;
      s.k = 8'd44;
      repeat (20) begin
        ok = std::randomize(
            v, s
        ) with {
          v == s.r;
          s.r < 7'd20;
        };
        `checkd(ok, 1);
        `checkd(v, s.r);
        `checkd(s.k, 8'd44);
        if (s.r >= 7'd20) `stop;
      end
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

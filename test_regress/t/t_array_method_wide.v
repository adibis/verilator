// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkh(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got='h%x exp='h%x\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

module t;

  function automatic bit [64:0] flip(bit [64:0] x);
    return x ^ 65'h1;
  endfunction
  function automatic int low_byte(bit [64:0] x);
    return int'(x[7:0]);
  endfunction

  initial begin
    // Test: reductions with 'with' on a fixed array of wide items
    begin
      bit [64:0] fx[3:1];
      int fb[2];
      fx = '{65'h1_0000_0000_8000_0001, 65'h0_ffff_ffff_8000_0003, 65'h1_2345_6789_abcd_ef01};
      fb = '{1, 2};
      `checkh(fx.sum() with (item), 65'h123456789abcdef05);
      `checkh(fx.product() with (item), 65'hd59e259e0369cd03);
      `checkh(fx.and() with (item), 65'h80000001);
      `checkh(fx.or() with (item), 65'h1ffffffffabcdef03);
      `checkh(fx.xor() with (item), 65'hdcba9876abcdef03);
      `checkh(fx.sum() with (item + 1), 65'h123456789abcdef08);
      `checkh(fx.sum() with (65'(fb.sum() with (item))), 65'h9);
    end

    // Test: reductions on a dynamic array of wide items
    begin
      bit [94:0] d[];
      d = '{95'h7fff_0000_0000_0000_0000_0001, 95'h4000_0000_ffff_ffff_ffff_ffff, 95'h3};
      `checkh(d.sum(), 95'h3fff00010000000000000003);
      `checkh(d.and(), 95'h1);
      `checkh(d.sum() with (item << 1), 95'h7ffe00020000000000000006);
      `checkh(d.product() with (item), 95'h40030002fffffffffffffffd);
    end

    // Test: reductions on a queue of wide items, including an empty queue
    begin
      bit [64:0] q[$];
      bit [64:0] e[$];
      q = '{65'h1_0000_0000_8000_0001, 65'h1_2345_6789_abcd_ef01};
      `checkh(q.or() with (item), 65'h123456789abcdef01);
      `checkh(q.xor() with (item), 65'h234567892bcdef00);
      `checkh(q.product(), 65'hf92c5f0a2bcdef01);
      `checkh(q.sum() with (item), 65'h2345678a2bcdef02);
      `checkh(e.and() with (item), 65'h0);
      `checkh(e.product() with (item), 65'h0);
    end

    // Test: wide results of 'with' over narrow associative and dynamic arrays
    begin
      int unsigned a[int];
      int n[];
      a[-3] = 32'hffff_ffff;
      a[4] = 32'hffff_fffe;
      a[9] = 5;
      n = '{7, 32'h7fff_ffff};
      `checkh(a.sum() with (65'(item)), 65'h200000002);
      `checkh(a.product() with (65'(item)), 65'hfffffff10000000a);
      `checkh(a.or() with (65'(item) << 40), 65'h1ffffff0000000000);
      `checkh(n.sum() with (95'(item) << 40), 95'h800000060000000000);
    end

    // Test: wide items copied inside the 'with' expression
    begin
      bit [64:0] q[$];
      bit [64:0] fx[2];
      bit [64:0] r[$];
      q = '{65'h11, 65'h20, 65'h1_0000_0000_0000_0030};
      fx = '{65'h11, 65'h1_0000_0000_0000_0020};
      `checkh(q.sum() with (flip(item)), 65'h1_0000_0000_0000_0062);
      `checkh(fx.sum() with (flip(item)), 65'h1_0000_0000_0000_0031);
      `checkh(q.sum() with (item[0] ? item : '0), 65'h11);
      `checkh(fx.sum() with (item[0] ? item : '0), 65'h11);
      r = q.find(x) with (low_byte(x) > 17);
      `checkh(r.size(), 2);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end

endmodule

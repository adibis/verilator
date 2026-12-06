// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkh(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got='h%x exp='h%x\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define checkp(gotv,expv_s) do begin string gotv_s; gotv_s = $sformatf("%p", gotv); if ((gotv_s) != (expv_s)) begin $write("%%Error: %s:%0d:  got='%s' exp='%s'\n", `__FILE__,`__LINE__, (gotv_s), (expv_s)); `stop; end end while(0);
// verilog_format: on

module t;

  initial begin
    // Test: signed items order by their signed value
    begin
      int q[$];
      int r[$];
      q = '{-1, 2, 3, -7};
      r = q.min();
      `checkh(r[0], -7);
      r = q.max();
      `checkh(r[0], 3);
      q.sort();
      `checkp(q, "'{'hfffffff9, 'hffffffff, 'h2, 'h3}");
      q.rsort();
      `checkp(q, "'{'h3, 'h2, 'hffffffff, 'hfffffff9}");
    end

    begin
      byte f[1:3];
      byte r[$];
      f = '{8'sd5, -8'sd128, 8'sd127};
      r = f.min(x) with (x);
      `checkh(r[0], -8'sd128);
      r = f.max();
      `checkh(r[0], 8'sd127);
      f.sort();
      `checkh(f[1], -8'sd128);
      `checkh(f[3], 8'sd127);
      f.reverse();
      `checkh(f[1], 8'sd127);
      r = f.unique();
      `checkh(r.size(), 3);
    end

    begin
      longint d[];
      longint r[$];
      d = '{64'sd1, -64'sd2, 64'sh7fff_ffff_ffff_ffff};
      r = d.min();
      `checkh(r[0], -64'sd2);
      d.rsort(x) with (x);
      `checkp(d, "'{'h7fffffffffffffff, 'h1, 'hfffffffffffffffe}");
    end

    begin
      shortint a[int];
      bit signed [6:0] s[$];
      bit signed [6:0] rs[$];
      shortint r[$];
      a[3] = -16'sd5;
      a[-9] = 16'sd4;
      a[20] = -16'sd32768;
      r = a.min();
      `checkh(r[0], -16'sd32768);
      r = a.max(x) with (x);
      `checkh(r[0], 16'sd4);
      r = a.unique();
      `checkh(r.size(), 3);
      s = '{7'sd63, -7'sd64, 7'sd0};
      rs = s.min();
      `checkh(rs[0], -7'sd64);
      s.sort();
      `checkh(s[0], -7'sd64);
    end

    // Test: wide signed items
    begin
      bit signed [64:0] q[$];
      bit signed [64:0] r[$];
      q = '{65'sd3, -65'sd1, 65'sh0_ffff_ffff_ffff_ffff};
      r = q.min();
      `checkh(r[0], -65'sd1);
      q.sort();
      `checkh(q[0], -65'sd1);
      `checkh(q[2], 65'sh0_ffff_ffff_ffff_ffff);
    end
    begin
      bit signed [99:0] f[3];
      bit signed [99:0] r[$];
      f = '{-100'sd5, 100'sd3, -100'sd7};
      r = f.max();
      `checkh(r[0], 100'sd3);
      f.rsort();
      `checkh(f[0], 100'sd3);
      `checkh(f[2], -100'sd7);
    end

    // Test: typedef, enum and packed struct items
    begin
      typedef bit signed [6:0] s7_t;
      typedef bit [6:0] u7_t;
      typedef enum int {NEG = -3, ZER = 0, POS = 4} e_t;
      typedef struct packed signed {
        bit [3:0] hi;
        bit [3:0] lo;
      } ps_t;
      s7_t s[$];
      u7_t u[$];
      e_t e[$];
      ps_t p[$];
      s7_t rs[$];
      u7_t ru[$];
      e_t re[$];
      ps_t rp[$];
      s = '{7'sd1, -7'sd3, 7'sd2};
      rs = s.min();
      `checkh(rs[0], -7'sd3);
      s.sort(x) with (x);
      `checkh(s[0], -7'sd3);
      u = '{7'd1, 7'd100, 7'd2};
      ru = u.max();
      `checkh(ru[0], 7'd100);
      e = '{ZER, POS, NEG};
      re = e.min();
      `checkh(re[0], NEG);
      e.rsort();
      `checkh(e[2], NEG);
      p = '{8'h01, 8'h80, 8'h7f};
      rp = p.max();
      `checkh(rp[0], 8'h7f);
      rp = p.min(x) with (x);
      `checkh(rp[0], 8'h80);
    end

    // Test: a signed 'with' key orders unsigned items by the signed key
    begin
      byte unsigned q[$];
      byte unsigned r[$];
      q = '{8'd1, 8'd200, 8'd100};
      r = q.min(x) with (signed'(x));
      `checkh(r[0], 8'd200);
      r = q.max();
      `checkh(r[0], 8'd200);
      q.sort(x) with (signed'(x));
      `checkp(q, "'{'hc8, 'h1, 'h64}");
      q.sort(x) with ($sformatf("%0d", x));
      `checkp(q, "'{'h1, 'h64, 'hc8}");
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end

endmodule

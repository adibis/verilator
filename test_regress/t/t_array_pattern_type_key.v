// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkh(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got='h%x exp='h%x\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

package pkg;
  typedef int int_t;
  typedef logic [6:0] u7_t;
  typedef bit [32:0] u33_t;
  typedef enum {RED, GREEN, BLUE} color_t;
  class C;
  endclass
endpackage

module sub #(
    parameter int P[3] = '{default: 0}
);
endmodule

module t;
  localparam int LP[4] = '{1: 7, int: 3};
  sub #(.P('{0: 1, int: 2})) u_sub ();

  initial begin
    // Index keys take precedence over type keys, which take precedence over default
    automatic int a[4] = '{int: 1};
    automatic int b[0:3] = '{0: 5, int: 2, default: 9};
    automatic int c[3:1] = '{2: 4, int: 6, default: 9};
    `checkh(a[0], 1);
    `checkh(a[3], 1);
    `checkh(b[0], 5);
    `checkh(b[1], 2);
    `checkh(b[3], 2);
    `checkh(c[3], 6);
    `checkh(c[2], 4);
    `checkh(c[1], 6);
    `checkh(LP[0], 3);
    `checkh(LP[1], 7);
    `checkh(LP[3], 3);
    `checkh(u_sub.P[0], 1);
    `checkh(u_sub.P[1], 2);
    `checkh(u_sub.P[2], 2);
  end

  initial begin
    // The last matching type key applies; typedefs match their types
    automatic int e[2] = '{int: 1, int: 2};
    automatic shortint f[3] = '{int: 1, shortint: 2, default: 3};
    automatic int g[2] = '{pkg::int_t: 11};
    automatic pkg::int_t h[2] = '{int: 12};
    automatic bit signed [7:0] bs[2] = '{byte: 8'h7c};
    automatic pkg::color_t col[3] = '{2: pkg::RED, pkg::color_t: pkg::BLUE};
    automatic pkg::C c0 = new;
    automatic pkg::C cs[2] = '{pkg::C: c0};
    `checkh(e[0], 2);
    `checkh(e[1], 2);
    `checkh(f[0], 16'd2);
    `checkh(f[2], 16'd2);
    `checkh(g[1], 11);
    `checkh(h[1], 12);
    `checkh(bs[1], 8'h7c);
    `checkh(col[0], pkg::BLUE);
    `checkh(col[2], pkg::RED);
    `checkh(cs[1] == c0, 1'b1);
  end

  initial begin
    // Odd widths, packed arrays, and values computed at run time
    int v;
    pkg::u7_t p7[2:4];
    pkg::u33_t p33[2];
    logic [2:0][6:0] pk;
`ifdef VERILATOR
    v = $c32("0x55");
`else
    v = 'h55;
`endif
    p7 = '{3: 7'h11, pkg::u7_t: v[6:0]};
    p33 = '{pkg::u33_t: {v[0], 32'hdeadbeef}};
    pk = '{pkg::u7_t: v[6:0] + 7'd1};
    `checkh(p7[2], 7'h55);
    `checkh(p7[3], 7'h11);
    `checkh(p7[4], 7'h55);
    `checkh(p33[1], 33'h1deadbeef);
    `checkh(pk, {3{7'h56}});
  end

  initial begin
    // Type keys not matching an array element apply within it, before the default
    automatic int m1[2][3] = '{int: 4};
    automatic int m2[1:2][3] = '{2: '{default: 1}, int: 4};
    automatic int w5[2][3] = '{int: 9, default: '{default: 0}};
    `checkh(m1[1][2], 4);
    `checkh(m2[1][0], 4);
    `checkh(m2[2][2], 1);
    `checkh(w5[0][1], 9);
  end

  initial begin
    #1;
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

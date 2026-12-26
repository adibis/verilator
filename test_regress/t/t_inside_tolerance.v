// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkh(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0x exp=%0x (%s !== %s)\n", `__FILE__,`__LINE__, (gotv), (expv), `"gotv`", `"expv`"); `stop; end while(0);
// verilog_format: on

module t;
  function automatic int caseInside(int i, int c);
    case (i) inside
      [c +/- 2]: return 1;
      [100 +%- 10], 200: return 2;
      [-50 +/- 1.5]: return 3;
      default: return 0;
    endcase
  endfunction

  function automatic int caseReal(real r);
    case (r) inside
      [10.0 +/- 2.0]: return 1;
      default: return 0;
    endcase
  endfunction

  localparam bit PIN = 12 inside {[10 +/- 2]};
  localparam bit POUT = 13 inside {[10 +/- 2]};
  localparam int PCASE = caseInside(-49, 0);
  localparam int PCASE2 = caseInside(91, 0);

  initial begin
    // Test: integral center, negative and real tolerances, case inside, dist
    for (int i = -60; i <= 20; ++i) begin
      automatic int c = 3 + i / 10;
      `checkh(i inside {[c +/- 4]}, (i >= c - 4 && i <= c + 4));
      `checkh(i inside {[c +/- -4]}, (i >= c - 4 && i <= c + 4));
      `checkh(i inside {1, [10 +/- 2]}, (i == 1 || (i >= 8 && i <= 12)));
      `checkh(i inside {[3 +/- 1.9]}, (i >= 2 && i <= 4));
      `checkh(i inside {[3 +/- -1.9]}, (i >= 2 && i <= 4));
      `checkh(caseInside(i, 5), (i >= 3 && i <= 7) ? 1 : (i >= -51 && i <= -49) ? 3 : 0);
      `checkh(i dist {[10 +/- 2] := 1}, (i >= 8 && i <= 12));
    end
    `checkh(PIN, 1'b1);
    `checkh(POUT, 1'b0);
    `checkh(PCASE, 3);
    `checkh(PCASE2, 2);
    // Test: percent tolerance, computed in real and truncated for an integral center
    for (int i = -20; i <= 20; ++i) begin
      `checkh(i inside {[7 +%- 25]}, (i >= 6 && i <= 8));
      `checkh(i inside {[-7 +%- 25]}, (i >= -8 && i <= -6));
      `checkh(i inside {[-10 +%- 10]}, (i >= -11 && i <= -9));
      `checkh(i dist {[20 +%- 10] :/ 1}, (i >= 18));
      `checkh(caseInside(i + 100, 0), (i >= -10 && i <= 10) ? 2 : 0);
    end
    for (int k = 0; k < 256; ++k) begin
      automatic bit [7:0] u = 8'(k);
      automatic bit [7:0] a8 = 8'd200;
      automatic bit [7:0] b8 = 8'd10;
      automatic int ai = 100000;
      automatic int v = k * 1000000 - 100000000;
      automatic real r = k * 0.125;
      automatic bit [64:0] cw = 65'h1_0000_0000_0000_0000;
      automatic bit [64:0] w = cw + 65'(k) - 65'd128;
      automatic logic [4:0] cl = 5'd8;
      `checkh(u inside {[a8 +%- b8]}, (u >= 8'd180 && u <= 8'd220));
      `checkh(v inside {[ai +%- ai]}, (v >= -99900000 && v <= 100100000));
      `checkh(r inside {[7.0 +%- 25]}, (r >= 5.25 && r <= 8.75));
      `checkh(w inside {[cw +%- 0.0000000000000005]}, (w >= cw - 65'd92 && w <= cw + 65'd92));
      `checkh(5'(k) inside {[cl +%- 50]}, (5'(k) >= 5'd4 && 5'(k) <= 5'd12));
    end
    // Test: real center
    for (int k = 0; k < 40; ++k) begin
      automatic real r = 4.0 + k * 0.125;
      automatic real a = 7.0 + (k % 3);
      `checkh(r inside {[a +/- 1]}, (r >= a - 1.0 && r <= a + 1.0));
      `checkh(r inside {[a +/- -0.5]}, (r >= a - 0.5 && r <= a + 0.5));
      `checkh(r inside {[10.0 +/- 2]}, (r >= 8.0 && r <= 12.0));
      `checkh(caseReal(r), (r >= 8.0 && r <= 12.0) ? 1 : 0);
    end
    // Test: bounds in the type of the center
    for (int k = 0; k < 300; ++k) begin
      automatic bit [7:0] u = 8'(k);
      automatic bit [7:0] cu = 8'd250 + 8'(k / 100);
      automatic bit signed [6:0] s = 7'(k);
      automatic bit signed [6:0] cs = -7'sd50 + 7'(k / 100);
      automatic bit [64:0] w = 65'h1_0000_0000_0000_0000 + 65'(k) - 65'd150;
      automatic bit [64:0] cw = 65'h1_0000_0000_0000_0000;
      automatic logic [4:0] cl = 5'd8;
      `checkh(u inside {[cu +/- 8'd3]}, (u >= cu - 8'd3 && u <= cu + 8'd3));
      `checkh(u inside {[8'd254 +/- 3]}, (u >= 8'd1 && u <= 8'd251));
      `checkh(u inside {[100 +/- 3]}, (u >= 8'd97 && u <= 8'd103));
      `checkh(s inside {[cs +/- 5]}, (s >= cs - 7'sd5 && s <= cs + 7'sd5));
      `checkh(w inside {[cw +/- 100]}, (w >= cw - 65'd100 && w <= cw + 65'd100));
      `checkh(5'(k) inside {[cl +/- 4]}, (5'(k) >= 5'd4 && 5'(k) <= 5'd12));
    end
    // Test: center narrower than the compared value, bounds extended as values of its type
    for (int k = 0; k < 300; ++k) begin
      automatic bit [15:0] w16 = 16'(k);
      automatic int si = k - 150;
      automatic bit [7:0] cv = 8'd10 + 8'(k / 3);
      automatic bit signed [6:0] cs = -7'sd50 + 7'(k / 100);
      `checkh(w16 inside {[8'd254 +/- 3]}, (w16 >= 16'd1 && w16 <= 16'd251));
      `checkh(si inside {[8'd254 +/- 3]}, (si >= 1 && si <= 251));
      `checkh(si inside {[cs +/- 5]}, (si >= int'(cs) - 5 && si <= int'(cs) + 5));
      `checkh(si inside {[-7'sd62 +/- 5]}, (si >= -57 && si <= 61));
      `checkh(w16 inside {[8'd100 +%- 10]}, (w16 >= 16'd90 && w16 <= 16'd110));
      `checkh(w16 dist {[8'd100 +/- 3] := 1}, (w16 >= 16'd97 && w16 <= 16'd103));
      `checkh(si inside {[cv +/- 3], 1000}, (si >= int'(cv) - 3 && si <= int'(cv) + 3));
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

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
  bit one = 1'b1;

  function automatic bit in_wide(logic signed [64:0] w);
    return (w inside {[-3:12]}) && one;
  endfunction

  function automatic int in_case(int v);
    case (v) inside
      [-10:8'd200]: return 1;
      default: return 0;
    endcase
  endfunction
  localparam int IN_CASE_5 = in_case(5);

  function automatic int in_real(int v);
    case (v) inside
      [0:2.5]: return 1;
      default: return 0;
    endcase
  endfunction
  localparam int IN_REAL_2 = in_real(2);
  localparam int IN_REAL_3 = in_real(3);

  initial begin
    int n;
    int got;
    for (int j = -8; j < 16; ++j) begin
      // Signed ranges under logical operators and conditions
      `checkd((j inside {[-1:12]}) && one, j >= -1 && j <= 12);
      `checkd((j inside {[-5:-2]}) || !one, j >= -5 && j <= -2);
      `checkd(!(j inside {[-3:$]}), j < -3);
      `checkd((j inside {[$:-2]}) ? 1 : 0, j <= -2 ? 1 : 0);
      `checkd(in_wide(65'(j)), j >= -3 && j <= 12);
      got = 0;
      if (j inside {-7, [-2:3]}) got = 1;
      `checkd(got, j == -7 || (j >= -2 && j <= 3) ? 1 : 0);
      n = 0;
      while ((j inside {[-6:-4]}) && n < 3) ++n;
      `checkd(n, j >= -6 && j <= -4 ? 3 : 0);
      case (j) inside
        [-8:-6]: got = 1;
        [-1:1]: got = 2;
        default: got = 0;
      endcase
      `checkd(got, j <= -6 ? 1 : j >= -1 && j <= 1 ? 2 : 0);
    end
  end

  initial begin
    real r;
    string s;
    r = -0.5;
    `checkd((r inside {[-1.5:2.5]}) && one, 1'b1);
    r = 0.25;
    `checkd((r inside {[0.5:2.5]}) && one, 1'b0);
    s = "c";
    `checkd((s inside {["b":"d"]}) && one, 1'b1);
    s = "e";
    `checkd((s inside {["b":"d"]}) && one, 1'b0);

    // Negative values are outside a range with an unsigned high bound
    begin
      int vals[4];
      bit b;
      int got;
      vals = '{-1, 5, 200, 300};
      for (int i = 0; i < 4; ++i) begin
        `checkd((vals[i] inside {[-10:8'd200]}) && one, vals[i] == 5 || vals[i] == 200);
      end
      foreach (vals[k]) begin
        case (vals[k]) inside
          [-10:8'd200]: got = 1;
          default: got = 0;
        endcase
        `checkd(got, vals[k] == 5 || vals[k] == 200 ? 1 : 0);
        `checkd(in_case(vals[k]), vals[k] == 5 || vals[k] == 200 ? 1 : 0);
      end
      `checkd(IN_CASE_5, 1);
      b = vals[1] inside {[-10:8'd200]};
      `checkd(b, 1'b1);
      b = vals[3] inside {[-10:8'd200]};
      `checkd(b, 1'b0);
    end

    // Integral items next to a real item keep their integer results
    begin
      bit [63:0] wv;
      longint lv;
      longint unsigned uv;
      longint la[1];
      bit b;
      wv = 64'b1111;
      lv = 64'sd1152921504606846977;
      uv = -3;
      la[0] = lv;
      `checkd((wv inside {64'b11?1, 2.5}) && one, 1'b1);
      `checkd((lv inside {64'sd1152921504606846976, 0.5}) && one, 1'b0);
      `checkd((uv inside {-3, 0.5}) && one, 1'b1);
      `checkd((lv inside {la, 0.5}) && one, 1'b1);
      b = lv inside {64'sd1152921504606846976, 0.5};
      `checkd(b, 1'b0);
    end

    // A real bound compares as real
    `checkd(IN_REAL_2, 1);
    `checkd(IN_REAL_3, 0);
    for (longint j = -4; j < 4; ++j) begin
      bit b;
      `checkd((j inside {[-2.5:1.5]}) && one, j >= -2 && j <= 1);
      b = j inside {[-2.5:1.5]};
      `checkd(b, j >= -2 && j <= 1);
      `checkd((j inside {[1:2.5]}) || !one, j == 1 || j == 2);
      `checkd(in_real(int'(j)), j >= 0 && j <= 2 ? 1 : 0);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

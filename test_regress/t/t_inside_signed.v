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

  function automatic int in_narrow(logic signed [1:0] v);
    case (v) inside
      [-1:8'd200]: return 1;
      default: return 0;
    endcase
  endfunction
  localparam int IN_NARROW = in_narrow(-1);

  function automatic bit in_ret(int v);
    return v inside {[-2:8'd200]};
  endfunction

  int cx = -1;
  wire cw = cx inside {[-2:8'd200]};
  final `checkd(cw, 1'b0);

  // A signed value against an unsigned high bound gives the same result in every form
  initial begin
    automatic int vals[3] = '{-1, 5, 300};
    foreach (vals[i]) begin
      automatic int x = vals[i];
      automatic bit exp = x == 5;
      automatic bit b;
      automatic int n = 0;
      b = x inside {[-2:8'd200]};
      `checkd(b, exp);
      b = 0;
      if (x inside {[-2:8'd200]}) b = 1;
      `checkd(b, exp);
      `checkd((x inside {[-2:8'd200]}) ? 1'b1 : 1'b0, exp);
      `checkd((x inside {[-2:8'd200]}) || !one, exp);
      `checkd(!(x inside {[-2:8'd200]}), !exp);
      while ((x inside {[-2:8'd200]}) && n < 2) ++n;
      `checkd(n, exp ? 2 : 0);
      `checkd(in_ret(x), exp);
      assert ((x inside {[-2:8'd200]}) == exp);
      case (x) inside
        [-2:8'd200]: b = 1;
        default: b = 0;
      endcase
      `checkd(b, exp);
      // Another item in the list does not change the range's compare
      case (x) inside
        [-2:8'd200], 32'd250: b = 1;
        default: b = 0;
      endcase
      `checkd(b, exp);
    end
    for (int x = -6; x < 4; ++x) begin
      automatic bit b;
      case (x) inside
        [-5:2], 32'd200: b = 1;
        default: b = 0;
      endcase
      `checkd(b, x >= -5 && x <= 2);
    end
  end

  // A context-determined value is computed at the compared width
  initial begin
    automatic bit signed [6:0] x = 9;
    automatic bit signed [6:0] y = 16;
    automatic bit b;
    b = (x * y) inside {[15'd140:15'd145]};
    `checkd(b, 1'b1);
    `checkd(((x * y) inside {[15'd140:15'd145]}) && one, 1'b1);
    case (x * y) inside
      [15'd140:15'd145]: b = 1;
      default: b = 0;
    endcase
    `checkd(b, 1'b1);
  end

  // A size cast sign-extends a narrower signed value before an unsigned compare
  function automatic int in_cast(logic signed [6:0] v);
    case (33'(v)) inside
      [33'h1_FFFF_FF00 : 33'h1_FFFF_FFFF]: return 1;
      default: return 0;
    endcase
  endfunction
  // verilator lint_off WIDTHEXPAND
  function automatic int in_cast_wide(logic signed [6:0] v);
    case (33'(v)) inside
      [64'h1_FFFF_FF00 : 64'h1_FFFF_FFFF]: return 1;
      default: return 0;
    endcase
  endfunction
  // verilator lint_on WIDTHEXPAND
  localparam int IN_CAST = in_cast(-1);
  initial begin
    automatic bit signed [6:0] s7 = -1;
    automatic bit b;
    b = 33'(s7) inside {[33'h1_FFFF_FF00 : 33'h1_FFFF_FFFF]};
    `checkd(b, 1'b1);
    `checkd((16'(s7) inside {[16'hFF00 : 16'hFFFF]}) && one, 1'b1);
    `checkd(in_cast(s7), 1);
    `checkd(IN_CAST, 1);
    `checkd(in_cast_wide(s7), 1);
    // verilator lint_off WIDTHEXPAND
    `checkd((33'(s7) inside {[64'h1_FFFF_FF00 : 64'h1_FFFF_FFFF]}) && one, 1'b1);
    // verilator lint_on WIDTHEXPAND
  end

  // A typedef'd real value keeps the compare chosen by the context, as a real bound does; a
  // typedef'd signed value follows the bound rules
  typedef real r_t;
  // verilator lint_off SHORTREAL
  typedef shortreal sr_t;
  // verilator lint_on SHORTREAL
  typedef byte signed sb_t;
  r_t rv = -1.0;
  sr_t sv = -1.0;
  initial begin
    automatic sb_t bv = -1;
    automatic bit b;
    // verilator lint_off REALCVT
    // verilator lint_off WIDTHEXPAND
    b = rv inside {[-1 : 32'hffff_fff0]};
    `checkd(b, 1'b1);
    b = sv inside {[-1 : 32'hffff_fff0]};
    `checkd(b, 1'b1);
    // verilator lint_on WIDTHEXPAND
    // verilator lint_on REALCVT
    `checkd((bv inside {[-2 : 5]}) && one, 1'b1);
    `checkd((bv inside {[-2 : 8'd5]}) && one, 1'b0);
    case (bv) inside
      [-2 : 8'd5]: b = 1;
      default: b = 0;
    endcase
    `checkd(b, 1'b0);
  end

  // A real bound against an integral value keeps the integer compare
  initial begin
    for (longint j = 0; j < 4; ++j) begin
      // verilator lint_off REALCVT
      automatic bit b = j inside {[0.75:2.25]};
      `checkd(b, j >= 1 && j <= 2);
      `checkd((j inside {[0.75:2.25]}) && one, j >= 1 && j <= 2);
      `checkd((j inside {[1:2.25]}) && one, j >= 1 && j <= 2);
      // verilator lint_on REALCVT
    end
  end

  // A real value compares as real, also when folded to a constant and in case inside
  initial begin
    automatic int cr;
    for (int k = -3; k <= 3; ++k) begin
      automatic real r = k * 0.75;
      automatic bit b = r inside {[-1 : 1]};
      `checkd(b, k >= -1 && k <= 1);
      case (r) inside
        [-1 : 1]: cr = 1;
        [3'd2 : 2.25]: cr = 2;
        default: cr = 0;
      endcase
      `checkd(cr, (k >= -1 && k <= 1) ? 1 : k == 3 ? 2 : 0);
    end
  end

  // A narrower signed value is zero-extended for an unsigned compare
  initial begin
    automatic logic signed [1:0] n2 = -1;
    bit b;
    b = n2 inside {[-1:8'd200]};
    `checkd(b, 1'b1);
    `checkd((n2 inside {[-1:8'd200]}) && one, 1'b1);
    case (n2) inside
      [-1:8'd200]: b = 1;
      default: b = 0;
    endcase
    `checkd(b, 1'b1);
    `checkd(in_narrow(n2), 1);
    `checkd(IN_NARROW, 1);
  end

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
      b = vals[0] inside {[-10:8'd200]};
      `checkd(b, 1'b0);
      b = vals[1] inside {[-10:8'd200]};
      `checkd(b, 1'b1);
      b = vals[3] inside {[-10:8'd200]};
      `checkd(b, 1'b0);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

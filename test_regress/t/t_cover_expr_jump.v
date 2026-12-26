// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// An expression in a leg that leaves through return or break counts each time it is evaluated

module t (  /*AUTOARG*/
    // Inputs
    clk
);

  input clk;

  int cyc = 1;
  logic a, b, c;
  int jsum;

  function automatic int jump_begin(logic x, logic y);
    if (x) begin
      c = x && y;  // CHECK_COVER(0,"top.t","(x==1 && y==1) => 1",2)
      return 1;
    end
    return 0;
  endfunction

  function automatic int jump_leg(logic x, logic y);
    if (y) return int'(x && y);  // CHECK_COVER(0,"top.t","(x==0) => 0",3)
    return 2;
  endfunction

  function automatic int jump_case(int k, logic x, logic y);
    case (k)
      1: return int'(x || y);  // CHECK_COVER(0,"top.t","(x==0 && y==0) => 0",1)
      default: ;
    endcase
    return 3;
  endfunction

  always @(posedge clk) begin
    a = cyc[0];
    b = cyc[1];
    jsum = jump_begin(a, b) + jump_leg(a, b) + jump_case(cyc % 3, a, b);
    for (int i = 0; i < 4; ++i) begin
      c = a && b;  // CHECK_COVER(0,"top.t","(a==0) => 0",11)
      if (i == cyc % 4) break;
    end
    if (cyc == 10) begin
      $write("*-* All Finished *-*\n");
      $finish;
    end
    cyc <= cyc + 1;
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// A leg that leaves through return, break, continue or disable counts each time it runs

module t (  /*AUTOARG*/
    // Inputs
    clk
);

  input clk;

  int cyc = 1;
  int jsum;
  int jdo;

  function automatic int jump_if(int x);
    if (x > 7) return 1;  // CHECK_COVER(0,"top.t","elsif",3)
    else if (x[0]) return 2;  // CHECK_COVER(0,"top.t","if",4)
    else return 3;  // CHECK_COVER(-1,"top.t","else",3)
  endfunction

  function automatic int jump_case(int x);
    case (x)
      4: return 1;  // CHECK_COVER(0,"top.t","case",1)
      default: ;
    endcase
    return 0;
  endfunction

  always @(posedge clk) begin
    jsum = jump_if(cyc) + jump_case(cyc);
    for (int i = 0; i < 4; ++i) begin  // CHECK_COVER(0,"top.t","block",25)
      if (i == cyc % 4) break;  // CHECK_COVER(0,"top.t","if",10)
      if (i % 2 == cyc % 2) continue;  // CHECK_COVER(0,"top.t","if",5)
      jsum += i;
    end
    begin : jump_blk
      if (cyc[0]) disable jump_blk;  // CHECK_COVER(0,"top.t","if",5)
      jsum += 1;
    end
    jdo = 0;
    do begin  // CHECK_COVER(0,"top.t","block",10)
      jdo += 1;
      if (jdo == cyc % 3 + 1) break;
    end while (jdo < 3);  // CHECK_COVER(0,"top.t","block",20)
    if (cyc == 10) begin
      $write("*-* All Finished *-*\n");
      $finish;
    end
    cyc <= cyc + 1;
  end
endmodule

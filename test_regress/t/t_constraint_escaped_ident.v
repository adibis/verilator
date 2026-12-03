// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// Escaped identifiers (IEEE 1800-2023 5.6.1) in constraints
class Cls;
  rand bit [6:0] \__Vdivisor ;
  rand bit [6:0] \a\nb ;
  rand bit [6:0] \q"t ;
  rand bit [6:0] \p%d ;
  rand bit [6:0] \s\\x ;
  rand bit [4:0] \oct\101 ;
  constraint c_hard {
    \__Vdivisor == 7'd3;
    \a\nb == 7'd5;
    \q"t == 7'd9;
    \p%d > 7'd100;
    \oct\101 inside {[3 : 5]};
  }
  constraint c_soft {
    soft \s\\x == 7'd17;
    soft \p%d == 7'd111;
  }
endclass

module t;
  // A macro argument loses the space that ends an escaped identifier, so those use if checks
  initial begin
    begin
      automatic Cls c = new;
      int ok;
      automatic int seen = 0;
      repeat (20) begin
        ok = c.randomize();
        `checkd(ok, 1);
        if (c.\__Vdivisor != 3) `stop;
        if (c.\a\nb != 5) `stop;
        if (c.\q"t != 9) `stop;
        if (c.\p%d != 111) `stop;
        if (c.\s\\x != 17) `stop;
        if (c.\oct\101 < 3 || c.\oct\101 > 5) `stop;
        seen |= 1 << c.\oct\101 ;
      end
      `checkd(seen, 'b111000);
      repeat (5) begin
        ok = c.randomize() with {
          \s\\x == 7'd42;
          soft \a\nb == 7'd6;
        };
        `checkd(ok, 1);
        if (c.\s\\x != 42) `stop;
        if (c.\a\nb != 5) `stop;
      end
    end
    begin
      bit [6:0] \l\t"% ;
      int ok;
      repeat (5) begin
        ok = std::randomize(\l\t"% ) with {
          \l\t"% inside {[7'd10 : 7'd12]};
          soft \l\t"% == 7'd11;
        };
        `checkd(ok, 1);
        if (\l\t"% != 11) `stop;
      end
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

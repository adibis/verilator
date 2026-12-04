// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class DistBoundAbove64;
  rand bit [64:0] x;
  constraint c {x dist {[65'h1_0000_0000_0000_0000 : 65'h1_0000_0000_0000_0005] := 1, 65'd20 := 1};}
endclass

class DistSignedBoundAbove64;
  rand bit signed [64:0] x;
  constraint c {x dist {[65'sh1_ffff_ffff_ffff_fffe : 65'sd1] := 1, 65'sd5 := 4};}
endclass

class DistVarBoundWide;
  rand bit [64:0] x;
  bit [64:0] lo = 3;
  bit [64:0] hi = 9;
  constraint c {x dist {[lo : hi] :/ 1, 65'd20 := 1};}
endclass

class DistSolvedBoundWideScaled;
  rand bit [64:0] x, hi;
  constraint c {
    hi inside {[65'd5 : 65'd9]};
    x dist {[65'd3 : hi] := 1, 65'd20 := 1};
  }
endclass

module t;
  initial begin
    automatic DistBoundAbove64 a = new;
    automatic DistSignedBoundAbove64 b = new;
    automatic DistVarBoundWide c = new;
    automatic DistSolvedBoundWideScaled d = new;
    void'(a.randomize());
    void'(b.randomize());
    void'(c.randomize());
    void'(d.randomize());
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2024 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class Packet;
  rand int one;
  rand int two;

  extern function void f();
  constraint cone;
  extern constraint ctwo;
  constraint cmissing;  // Ok per IEEE 1800-2023 18.5.1

endclass

constraint Packet::cone { one > 0 && one < 2; }

constraint Packet::ctwo { two > 1 && two < 3; }

function void Packet::f();
endfunction

class Outer #(int LIMIT = 4);
  class Inner;
    rand int x;
    extern constraint c;
  endclass
  class Mid;
    class Leaf #(int LO = 10);
      rand int y;
      constraint c;
      extern static constraint s;
    endclass
  endclass
endclass

constraint Outer::Inner::c { x >= 0 && x < LIMIT; }

constraint Outer::Mid::Leaf::c { y inside {[LO:LO + 2]}; }

static constraint Outer::Mid::Leaf::s { y != LO + 1; }

package Pkg;
  class Outer;
    class Inner;
      rand int x;
      extern constraint c;
    endclass
  endclass
  constraint Outer::Inner::c { x inside {[3:5]}; }
endpackage

module t;

  Packet p;

  int v;

  initial begin
    p = new;
    v = p.randomize();
    if (v != 1) $stop;
    if (p.one != 1) $stop;
    if (p.two != 2) $stop;

    begin : nested
      automatic Outer#(7)::Inner i7 = new;
      automatic Outer#()::Inner i4 = new;
      automatic Outer#()::Mid::Leaf#(20) leaf = new;
      automatic Outer#()::Mid::Leaf#(20) leaf2 = new;
      automatic Outer#()::Mid::Leaf#() leafDefault = new;
      automatic Pkg::Outer::Inner pkgInner = new;
      automatic bit [7:0] seen = 0;
      automatic int ok;
      repeat (60) begin
        ok = i7.randomize();
        `checkd(ok, 1);
        `checkd(i7.x < 7, 1);
        seen[i7.x] = 1;
        ok = i4.randomize();
        `checkd(ok, 1);
        `checkd(i4.x < 4, 1);
        ok = leaf.randomize();
        `checkd(ok, 1);
        `checkd(leaf.y == 20 || leaf.y == 22, 1);
        ok = leafDefault.randomize();
        `checkd(ok, 1);
        `checkd(leafDefault.y == 10 || leafDefault.y == 12, 1);
        ok = pkgInner.randomize();
        `checkd(ok, 1);
        `checkd(pkgInner.x inside {[3:5]}, 1);
      end
      `checkd(seen, 8'h7f);
      leaf.s.constraint_mode(0);
      `checkd(leaf2.s.constraint_mode(), 0);
      `checkd(leafDefault.s.constraint_mode(), 1);
      seen = 0;
      repeat (60) begin
        ok = leaf.randomize();
        `checkd(ok, 1);
        seen[leaf.y - 20] = 1;
      end
      `checkd(seen, 8'h07);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

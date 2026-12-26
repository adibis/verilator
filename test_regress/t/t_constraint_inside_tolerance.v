// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkh(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0x exp=%0x (%s !== %s)\n", `__FILE__,`__LINE__, (gotv), (expv), `"gotv`", `"expv`"); `stop; end while(0);
// verilog_format: on

class Cls;
  rand int x;
  rand bit [7:0] y;
  rand int z;
  int c = 40;
  constraint c_x {x inside {[c +/- 3]};}
  constraint c_y {y inside {[100 +%- 10]};}
  constraint c_z {z dist {[-20 +/- 2] := 1, [20 +%- 10] :/ 1};}
endclass

class Narrow;  // centers narrower than the constrained value
  rand bit [39:0] w;
  rand bit [39:0] d;
  rand bit [15:0] u;
  rand int s;
  bit [7:0] c8 = 8'd254;
  bit signed [6:0] cs = -7'sd50;
  constraint c_w {w inside {[8 +/- 5]};}
  constraint c_d {d dist {[8 +/- 5] := 1};}
  constraint c_u {u inside {[c8 +/- 3]};}
  constraint c_s {s inside {[cs +/- 5]};}
endclass

module t;
  initial begin
    // Test: class constraints with inside and dist
    automatic Cls o = new;
    automatic int nlo = 0;
    int seen[int];
    repeat (200) begin
      int ok;
      ok = o.randomize();
      `checkh(ok, 1);
      `checkh(o.x inside {[37:43]}, 1'b1);
      `checkh(o.y inside {[90:110]}, 1'b1);
      `checkh(o.z inside {[-22:-18], [18:22]}, 1'b1);
      if (o.z < 0) ++nlo;
      seen[o.x] = 1;
    end
    `checkh(nlo > 20 && nlo < 180, 1'b1);
    `checkh(seen.size() > 4, 1'b1);

    // Test: centers narrower than the constrained value
    begin
      automatic Narrow n = new;
      repeat (20) begin
        int ok;
        ok = n.randomize();
        `checkh(ok, 1);
        `checkh(n.w inside {[3:13]}, 1'b1);
        `checkh(n.d inside {[3:13]}, 1'b1);
        `checkh(n.u inside {[1:251]}, 1'b1);
        `checkh(n.s inside {[-55:-45]}, 1'b1);
      end
    end

    // Test: inline constraint
    repeat (20) begin
      int ok;
      int v;
      ok = std::randomize(v) with {v inside {[1000 +/- 1]};};
      `checkh(ok, 1);
      `checkh(v inside {999, 1000, 1001}, 1'b1);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

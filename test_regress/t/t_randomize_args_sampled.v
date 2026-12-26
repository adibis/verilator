// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d: got=%0d exp=%0d\n", `__FILE__, `__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class Cls;
  rand int x;
  rand int y = 25;
  int calls;
  int y_active;
  constraint c_x {x inside {[1 : 10]};}
  constraint c_y {y inside {[20 : 30]};}
  function void pre_randomize();
    ++calls;
    if (y.rand_mode() != 0) y_active++;
  endfunction
endclass

module t (
    input clk
);
  Cls c_rose = new;
  Cls c_past = new;
  Cls c_stable = new;
  int cyc = 0;
  int n = 0;

  // Every evaluation of a sampled value function's argument randomizes only x
  /* verilator lint_off SIDEEFFECT */
  always @(posedge clk) if ($rose(c_rose.randomize(x) != 0)) n++;
  always @(posedge clk) if ($past(c_past.randomize(x)) != 0) n++;
  always @(posedge clk) if ($stable(c_stable.randomize(x))) n++;
  /* verilator lint_on SIDEEFFECT */

  always @(posedge clk) begin
    ++cyc;
    if (cyc == 5) begin
      `checkd(c_rose.calls > 4, 1);
      `checkd(c_rose.y_active, 0);
      `checkd(c_rose.y, 25);
      `checkd(c_past.calls > 0, 1);
      `checkd(c_past.y_active, 0);
      `checkd(c_past.y, 25);
      `checkd(c_stable.calls > 4, 1);
      `checkd(c_stable.y_active, 0);
      `checkd(c_stable.y, 25);
      $write("*-* All Finished *-*\n");
      $finish;
    end
  end
endmodule

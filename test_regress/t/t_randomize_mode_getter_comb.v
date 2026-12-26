// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// Processes that read rand_mode() or constraint_mode() follow the mode (IEEE 1800-2023 18.8, 18.9)

class Cls;
  static rand bit [6:0] s;
  rand bit [6:0] x;
  static constraint cs {s < 7'd9;}
  constraint cx {x < 7'd9;}
endclass

module sub (
    input int i,
    output int o
);
  assign o = i;
endmodule

module t;
  Cls c = new;
  int comb_s, comb_x, comb_cs, comb_cx, star_s, assign_s, port_s;
  always_comb comb_s = c.s.rand_mode();
  always_comb comb_x = c.x.rand_mode();
  always_comb comb_cs = c.cs.constraint_mode();
  always_comb comb_cx = c.cx.constraint_mode();
  always @* star_s = c.s.rand_mode();
  assign assign_s = c.s.rand_mode();
  sub u_sub (
      .i(c.s.rand_mode()),
      .o(port_s)
  );

  initial begin
    for (int i = 0; i < 3; ++i) begin
      automatic bit on = i % 2 == 0;
      c.s.rand_mode(on);
      c.x.rand_mode(!on);
      c.cs.constraint_mode(!on);
      c.cx.constraint_mode(on);
      #1;
      `checkd(comb_s, int'(on));
      `checkd(comb_x, int'(!on));
      `checkd(comb_cs, int'(!on));
      `checkd(comb_cx, int'(on));
      `checkd(star_s, int'(on));
      `checkd(assign_s, int'(on));
      `checkd(port_s, int'(on));
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

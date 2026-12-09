// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkh(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got='h%x exp='h%x\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

`default_nettype tri
// verilator lint_off IMPLICIT

module sub (
    a,
    y
);
  input a;
  output y;
  assign y = ~a;
endmodule

module t;
  logic clk = 0;
  logic [3:0] cyc = 0;
  logic [2:0] d = 0;
  logic en = 0;

  assign w = d[0];
  and g_and (n_and, d[1], d[2]);
  sub u_sub (
      .a(d[0]),
      .y(n_y)
  );
  bufif1 g_buf (n_z, d[1], en);

  always #5 clk = ~clk;

  always @(posedge clk) begin
    cyc <= cyc + 1;
    d <= d + 3'd3;
    en <= ~en;
  end

  always @(negedge clk) begin
    `checkh(w, d[0]);
    `checkh(n_and, d[1] & d[2]);
    `checkh(n_y, ~d[0]);
    if (en) begin
      `checkh(n_z, d[1]);
    end else begin
      `checkh(n_z, 1'bz);
    end
    if (cyc == 10) begin
      $write("*-* All Finished *-*\n");
      $finish;
    end
  end
endmodule

`default_nettype wire

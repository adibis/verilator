// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// Block events (IEEE 1800-2023 19.3) other than of a task or function of the covergroup's scope

package pkg;
  function automatic void f();
  endfunction
endpackage

module t;
  int v;

  function automatic void f();
  endfunction

  // verilog_format: off
  covergroup cg_package @@(begin pkg::f);
  // verilog_format: on
  endgroup
  // verilog_format: off
  covergroup cg_root @@(end $root.t.f);
  // verilog_format: on
  endgroup
  // verilog_format: off
  covergroup cg_block @@(begin blk);
  // verilog_format: on
  endgroup
  // verilog_format: off
  covergroup cg_variable @@(end v);
  // verilog_format: on
  endgroup

  initial begin : blk
    $finish;
  end
endmodule

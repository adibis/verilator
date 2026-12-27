// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// %p of a covergroup instance prints its members as for any class object, the option member
// among them, and no member made to collect its coverage (IEEE 1800-2023 21.2.1.6)

// verilog_format: off
`define stop $stop
`define checks(gotv,expv) do if ((gotv) != (expv)) begin $write("%%Error: %s:%0d:  got='%s' exp='%s'\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

module t;
  bit [3:0] x;
  bit [3:0] y;

  covergroup cg_plain;
  endgroup

  initial begin
    automatic cg_plain p = new;
    `checks($sformatf("%p", p), {"'{option:", $sformatf("%p", p.option), "}"});
  end

  covergroup cg_items(int lo);
    cp_x: coverpoint x;
    cp_y: coverpoint y {
      bins low = {[0 : 7]};
      bins high = {[8 : 15]};
    }
    xy: cross cp_x, cp_y;
  endgroup

  initial begin
    automatic cg_items i = new(3);
    x = 2;
    y = 9;
    i.sample();
    `checks($sformatf("%p", i), {"'{lo:'h3, option:", $sformatf("%p", i.option), "}"});
  end

  covergroup cg_trans;
    cp: coverpoint x {
      bins t12 = (1 => 2);
      bins t123 = (1 => 2 => 3);
    }
  endgroup

  initial begin
    automatic cg_trans tr = new;
    x = 1;
    tr.sample();
    x = 2;
    tr.sample();
    `checks($sformatf("%p", tr), {"'{option:", $sformatf("%p", tr.option), "}"});
  end

  class Cls;
    bit [3:0] v;
    covergroup ecg;
      coverpoint v;
    endgroup
    function new();
      ecg = new;
    endfunction
  endclass

  initial begin
    automatic Cls c = new;
    c.ecg.sample();
    `checks($sformatf("%p", c.ecg), {"'{option:", $sformatf("%p", c.ecg.option), "}"});
  end

  // A ref formal argument prints the value of its actual
  bit [6:0] r7;
  bit [64:0] w65;

  covergroup cg_ref(ref bit [6:0] r, const ref bit [64:0] w);
    cp_r: coverpoint r;
  endgroup

  initial begin
    automatic cg_ref rf = new(r7, w65);
    string exp;
    r7 = 7'h45;
    w65 = {1'b1, 64'h3};
    exp = {"'{r:'h45, w:'h10000000000000003, option:", $sformatf("%p", rf.option), "}"};
    `checks($sformatf("%p", rf), exp);
  end

  // Through another handle to the same instance, and a null handle
  initial begin
    automatic cg_plain p = new;
    cg_plain h;
    h = p;
    `checks($sformatf("%p", h), {"'{option:", $sformatf("%p", p.option), "}"});
    h = null;
    `checks($sformatf("%p", h), "null");
  end

  initial begin
    #1;
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class C;
  int v;
endclass

interface ifc;
  int s;
endinterface

module t;
  ifc i0 ();

  function automatic void clr(C o);
    o.v = 0;
  endfunction

  initial begin
    begin
      C a;
      int r, q;
      a = new;
      a.v = 1;
      r = (a.v == 1) ? 11 : 22;
      q = (a.v == 1) ? 33 : 44;
      `checkd(r, 11);
      `checkd(q, 33);
    end
    begin
      C a, b;
      int r;
      a = new;
      b = a;
      a.v = 1;
      r = (a.v == 1) ? 11 : 22;
      `checkd(r, 11);
      b.v = 0;
      r = (a.v == 1) ? 11 : 22;
      `checkd(r, 22);
      a.v = 1;
      r = (a.v == 1) ? 11 : 22;
      `checkd(r, 11);
      clr(b);
      r = (a.v == 1) ? 11 : 22;
      `checkd(r, 22);
    end
    begin
      virtual ifc va, vb;
      int r;
      va = i0;
      vb = i0;
      va.s = 1;
      r = (va.s == 1) ? 11 : 22;
      `checkd(r, 11);
      vb.s = 0;
      r = (va.s == 1) ? 11 : 22;
      `checkd(r, 22);
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

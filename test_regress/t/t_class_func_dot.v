// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2023 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define checks(gotv,expv) do if ((gotv) != (expv)) begin $write("%%Error: %s:%0d:  got='%s' exp='%s'\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class Cls_report_object;
  string m_msg;
  function string get_msg;
    return m_msg;
  endfunction
endclass

function Cls_report_object get_report_object;
  Cls_report_object c;
  c = new;
  c.m_msg = "hello";
  return c;
endfunction

module t;

  string s;

  // A system function result, a parenthesized expression or a concatenation as the root of a
  // method call (IEEE 1800-2023 A.8.2)
  initial begin
    automatic Cls_report_object a = new;
    automatic Cls_report_object b = new;
    automatic bit sel = 1'b1;
    a.m_msg = "first";
    b.m_msg = "second";
    `checkd($sformatf("%0d", a.m_msg.len() * 25).len(), 3);
    `checks($sformatf("<%s>", b.m_msg).substr(1, 3), "sec");
    `checks((sel ? a : b).get_msg(), "first");
    `checkd((sel ? b.m_msg : a.m_msg).len(), 6);
    `checkd({a.m_msg, b.m_msg}.len(), 11);
  end

  initial begin
    Cls_report_object _local_report_object;
    s = get_report_object().get_msg();
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

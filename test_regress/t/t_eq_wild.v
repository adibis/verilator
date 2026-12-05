// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Antmicro
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

module t;
  bit r;

  initial begin
    if (('bxz10 ==? 'bxxx0) !== 1) $stop;
    if (('bxz10 ==? 'bxxx1) !== 0) $stop;
    if (('bxz10 ==? 'bx1xx) !== 'x) $stop;
    if (('bxz10 !=? 'bxxx1) !== 1) $stop;
    if (('bxz10 !=? 'bxxx0) !== 0) $stop;
    if (('bxz10 !=? 'b1xx0) !== 'x) $stop;

    begin
      bit [6:0] a;
      bit [6:0] b;
      bit signed [64:0] wa;
      bit signed [64:0] wb;
      for (int i = 0; i < 8; ++i) begin
        a = 7'($urandom);
        b = i[0] ? a : a ^ 7'(i + 1);
        `checkd(a ==? b, i[0]);
        `checkd(a !=? b, !i[0]);
        `checkd(!(a ==? b), !i[0]);
        `checkd(!(a !=? b), i[0]);
        `checkd(!(a inside {b}), !i[0]);
        wa = 65'({$urandom, $urandom, $urandom});
        wb = i[0] ? wa : wa ^ (65'sd1 << 64);
        `checkd(wa !=? wb, !i[0]);
        `checkd(!(wa ==? wb), !i[0]);
      end
    end

    // string/real/shortreal is illegal so not tested here

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

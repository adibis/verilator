// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2023 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

typedef bit [4:0] u5_t;

package Pkg;
  let P = 11;
  let PP(a) = 30 + a;
endpackage

module t;

  let A = 10;
  let B() = 20;
  let C(a) = 30 + a;
  let D(a, b) = 30 + a + b;
  let E(a = 1, b = 7) = 30 + a + b;
  let F(untyped a) = 30 + a;
  let SAME(a) = a;
  let G(int a) = 30 + a;
  let H(signed a) = a;
  let NARROW(bit [3:0] v) = v;
  let SX(logic signed [6:0] v) = v;
  let CAT(logic [7:0] a, b) = {a, b};
  let MIXED(a, bit [2:0] b, c, untyped d) = {a, b, c, d};
  let DEF(bit [3:0] a = 8'h35, b = 2) = {a, b};
  let TDEF(u5_t v) = v;
  let TOINT(int a) = a;
  let FU(untyped a[2]) = a[0] + a[1];
  let FI(a[2]) = a[1];
  int arr[2] = '{5, 7};

  initial begin
    if (A != 10) $stop;
    if (A() != 10) $stop;
    if (B != 20) $stop;
    if (B() != 20) $stop;
    if (C(1) != (30 + 1)) $stop;
    if (C(.a(1)) != (30 + 1)) $stop;
    if (D(1, 2) != (30 + 1 + 2)) $stop;
    if (D(.a(1), .b(2)) != (30 + 1 + 2)) $stop;
    if (E(2) != (30 + 2 + 7)) $stop;
    if (E(.b(1)) != (30 + 1 + 1)) $stop;
    if (F(1) != (30 + 1)) $stop;
    if (Pkg::P != 11) $stop;
    if (Pkg::PP(6) != (30 + 6)) $stop;
    if (SAME(5) != 5) $stop;
    `checkd(G(1), 31);
    `checkd(H(1), 1'sb1);
    `checkd(30 + H(1), 29);
    `checkd(NARROW(8'hab), 4'hb);
    `checkd($bits(NARROW(8'hab)), 4);
    `checkd(SX(7'h7f), 7'sh7f);
    `checkd(30 + SX(7'h7f), 29);
    `checkd(CAT(9'h1ff, 9'h102), 16'hff02);
    `checkd($bits(CAT(1, 2)), 16);
    `checkd(MIXED(2'h3, 4'hf, 5'h12, 2'h1), 10'h3e9);
    `checkd(DEF(), 8'h52);
    `checkd(DEF(8'h1f), 8'hf2);
    `checkd(DEF(.b(3)), 8'h53);
    `checkd(TDEF(8'hff), 5'h1f);
    `checkd(TOINT(2.6), 3);
    `checkd(FU(arr), 12);
    `checkd(FI(arr), 7);
    for (int i = 0; i < 40; ++i) begin
      automatic logic [7:0] x = 8'(i * 37);
      `checkd(NARROW(x), x[3:0]);
      `checkd(SX(x), $signed(x[6:0]));
      `checkd(32'(SX(x)), 32'($signed(x[6:0])));
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end

endmodule

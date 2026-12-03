// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkh(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got='h%x exp='h%x\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0)
`define check_sw(y, d, n, p) do if ((n) | ~(p)) `checkh(y, d); else `checkh(y === 1'bz, 1'b1); while(0)
// verilog_format: on

module t;

  // Data, ncontrol and pcontrol each take 0, 1, x or z
  logic [1:0] dsel;
  logic [1:0] nsel;
  logic [1:0] psel;
  logic dv;
  logic nv;
  logic pv;
  wire d = (dsel == 2'd3) ? 1'bz : dv;
  wire n = (nsel == 2'd3) ? 1'bz : nv;
  wire p = (psel == 2'd3) ? 1'bz : pv;
  wire y;
  wire yref;
  cmos c1 (y, d, n, p);
  nmos (yref, d, n);
  pmos (yref, d, p);

  initial begin
    #1;
    `checkh(y === 1'bz, yref === 1'bz);
    if (yref !== 1'bz) `checkh(y, yref);
    for (int i = 0; i < 64; ++i) begin
      {dsel, nsel, psel} = 6'(i);
      dv = (dsel == 2'd2) ? 1'bx : dsel[0];
      nv = (nsel == 2'd2) ? 1'bx : nsel[0];
      pv = (psel == 2'd2) ? 1'bx : psel[0];
      #1;
      `checkh(y === 1'bz, yref === 1'bz);
      if (yref !== 1'bz) `checkh(y, yref);
      if (dsel != 2'd2 && !nsel[1] && !psel[1]) begin
        if (dsel == 2'd3) `checkh(y === 1'bz, 1'b1);
        else `check_sw(y, dsel[0], nsel[0], psel[0]);
      end
    end
  end

  // Arrays of instances
  logic [2:0] av;
  logic [2:0] an;
  logic [2:0] ap;
  wire [2:0] ya;
  // verilator lint_off ASCRANGE
  wire [1:3] yb;
  cmos ca[2:0] (ya, av, an, ap), cb[1:3] (yb, av, an, ap);
  // verilator lint_on ASCRANGE
  wire [1:0] yc;
  cmos cc[4:3] (yc, av[1], an[1], ap[1]);

  initial begin
    #100;
    for (int i = 0; i < 512; ++i) begin
      {av, an, ap} = 9'(i * 37);
      #1;
      `check_sw(ya[0], av[0], an[0], ap[0]);
      `check_sw(ya[1], av[1], an[1], ap[1]);
      `check_sw(ya[2], av[2], an[2], ap[2]);
      `check_sw(yb[1], av[2], an[2], ap[2]);
      `check_sw(yb[2], av[1], an[1], ap[1]);
      `check_sw(yb[3], av[0], an[0], ap[0]);
      `check_sw(yc[0], av[1], an[1], ap[1]);
      `check_sw(yc[1], av[1], an[1], ap[1]);
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end

endmodule

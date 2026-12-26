// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop;
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// Test std::randomize() with class handle variables: each object is randomized by its own
// randomize(), under its own constraints; a null handle is skipped

class Obj;
  rand bit [6:0] x;
  bit [7:0] k;
  int npre;
  constraint c_x {x > 7'd100;}
  function void pre_randomize();
    npre++;
  endfunction
endclass

module t;
  initial begin
    begin
      automatic Obj h = new;
      automatic Obj hn;
      automatic int ok;
      h.k = 8'd77;
      repeat (10) begin
        ok = std::randomize(h);
        `checkd(ok, 1);
        `checkd(h.k, 8'd77);
        if (h.x <= 7'd100) `stop;
      end
      `checkd(h.npre, 10);
      ok = std::randomize(hn);
      `checkd(ok, 1);
      if (hn != null) `stop;
    end
    begin
      automatic Obj ha[3:1];
      automatic Obj hq[$];
      automatic int ok;
      ha[1] = new;
      ha[3] = new;
      repeat (10) begin
        ok = std::randomize(ha);
        `checkd(ok, 1);
        if (ha[1].x <= 7'd100 || ha[3].x <= 7'd100) `stop;
        if (ha[2] != null) `stop;
      end
      `checkd(ha[3].npre, 10);
      hq.push_back(ha[1]);
      hq.push_back(ha[3]);
      ok = std::randomize(hq);
      `checkd(ok, 1);
      `checkd(hq.size(), 2);
      `checkd(ha[1].npre, 11);
    end
    begin
      automatic Obj h = new;
      automatic bit [7:0] v;
      automatic int ok;
      repeat (10) begin
        ok = std::randomize(v, h) with {v > 8'd200;};
        `checkd(ok, 1);
        if (v <= 8'd200 || h.x <= 7'd100) `stop;
      end
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

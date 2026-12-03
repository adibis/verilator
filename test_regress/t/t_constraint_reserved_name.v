// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

typedef enum bit [1:0] {A, B, C} e_t;

class Scalar;
  rand bit [6:0] _;
  rand e_t as;
  rand bit [14:0] y;
  constraint c {
    _ inside {[7'd6:7'd8]};
    as != A;
    y == 15'd1234 + 15'(_);
  }
endclass

class Arrays;
  rand bit [4:0] _[3];
  rand int as[];
  rand bit [6:0] k;
  constraint c_fixed {
    k inside {[1:9]};
    foreach (_[i]) _[i] == 5'(i + k);
    if (k > 0) unique {_};
  }
  constraint c_dyn {
    as.size() == 3;
    as.sum() == 30;
    unique {as};
  }
  function new();
    as = new[3];
  endfunction
endclass

class Order;
  rand bit _;
  rand bit [3:0] as;
  constraint c { _ -> as == 0; solve _ before as; }
endclass

class Sized;
  rand bit [2:0] as[];
  constraint c { as.size() == 3; }
endclass

class Soft;
  rand bit [6:0] as;
  rand bit [6:0] Vas;
  constraint c { soft as == 7'd7; disable soft Vas; }
endclass

class DisableSoft;
  rand bit [6:0] _;
  rand bit [6:0] as;
  rand bit [6:0] y;
  rand bit [6:0] w_as;
  constraint c1 { soft y == 7'd5; soft _ == 7'd3; soft as == 7'd4; soft w_as == 7'd9; }
  constraint c2 { disable soft _; disable soft as; }
endclass

module t;
  initial begin
    begin
      automatic Scalar sobj = new;
      automatic int seen = 0;
      int res;
      repeat (30) begin
        res = sobj.randomize();
        `checkd(res, 1);
        `checkd(sobj.y, 15'd1234 + 15'(sobj._));
        `checkd(sobj.as == A, 0);
        seen |= 1 << sobj._;
      end
      `checkd(seen, 'b1_1100_0000);
      sobj._.rand_mode(0);
      sobj._ = 7'd7;
      res = sobj.randomize() with { y == 15'd1241; };
      `checkd(res, 1);
      `checkd(sobj._, 7);
    end

    begin
      automatic Arrays aobj = new;
      int res;
      repeat (5) begin
        res = aobj.randomize();
        `checkd(res, 1);
        foreach (aobj._[i]) `checkd(aobj._[i], 5'(i + aobj.k));
        `checkd(aobj.as.size(), 3);
        `checkd(aobj.as.sum(), 30);
        `checkd(aobj.as[0] == aobj.as[1] || aobj.as[1] == aobj.as[2]
                || aobj.as[0] == aobj.as[2], 0);
      end
    end

    begin
      automatic Order oobj = new;
      automatic int ones = 0;
      int res;
      repeat (100) begin
        res = oobj.randomize();
        `checkd(res, 1);
        if (oobj._) begin
          `checkd(oobj.as, 0);
          ++ones;
        end
      end
      `checkd(ones > 25, 1);
    end

    begin
      automatic Sized zobj = new;
      int res;
      repeat (5) begin
        res = zobj.randomize() with { unique {as}; };
        `checkd(res, 1);
        `checkd(zobj.as.size(), 3);
        `checkd(zobj.as[0] == zobj.as[1] || zobj.as[1] == zobj.as[2] || zobj.as[0] == zobj.as[2], 0);
      end
    end

    begin
      automatic Soft fobj = new;
      int res;
      repeat (5) begin
        res = fobj.randomize();
        `checkd(res, 1);
        `checkd(fobj.as, 7);
      end
    end

    begin
      automatic DisableSoft dobj = new;
      int res;
      repeat (5) begin
        res = dobj.randomize();
        `checkd(res, 1);
        `checkd(dobj.y, 5);
        `checkd(dobj.w_as, 9);
      end
    end

    begin
      bit [6:0] _;
      int res;
      res = std::randomize(_) with { _ == 7'd11; };
      `checkd(res, 1);
      `checkd(_, 11);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

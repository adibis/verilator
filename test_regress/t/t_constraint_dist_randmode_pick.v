// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// The weighted pick of a dist is soft (IEEE 1800-2023 18.5.3), also while the rand_mode() of
// its variable can change, and a soft dist is dropped when it cannot hold (18.5.13).

class GatePick;
  rand bit [6:0] x;
  constraint cd {
    x dist {
      7'd1 := 1,
      7'd2 := 1
    };
  }
  constraint ch {x == 7'd2;}
endclass

// The same dist without rand_mode() calls.
class GatePickNoMode;
  rand bit [6:0] x;
  constraint cd {
    x dist {
      7'd1 := 1,
      7'd2 := 1
    };
  }
  constraint ch {x == 7'd2;}
endclass

class GateOp;
  rand int x;
  constraint cd {
    (2 * x) dist {
      [1 : 3] :/ 1
    };
  }
endclass

class GateSoft;
  rand bit [6:0] x;
  constraint cd {
    soft x dist {
      7'd1 := 1,
      7'd2 := 1
    };
  }
  constraint ch {x == 7'd5;}
endclass

class FrozenSoft;
  rand bit [6:0] x;
  rand bit [6:0] y;
  constraint cd {
    soft x dist {
      7'd1 := 1,
      [7'd2 : 7'd3] :/ 1
    };
  }
  constraint cy {y < 7'd100;}
endclass

module t;
  int ok;

  initial begin
    // A pick of a dist whose variable has rand_mode() calls does not override a hard constraint.
    begin
      automatic GatePick gp = new;
      gp.x.rand_mode(0);
      gp.x.rand_mode(1);
      repeat (20) begin
        ok = gp.randomize();
        `checkd(ok, 1);
        `checkd(gp.x, 2);
      end
    end
    begin
      automatic GatePickNoMode gn = new;
      repeat (20) begin
        ok = gn.randomize();
        `checkd(ok, 1);
        `checkd(gn.x, 2);
      end
    end
    // Only one value of the range is reachable, whatever the pick.
    begin
      automatic GateOp go = new;
      go.x.rand_mode(0);
      go.x.rand_mode(1);
      repeat (20) begin
        ok = go.randomize();
        `checkd(ok, 1);
        `checkd(2 * go.x, 2);
      end
    end
    // A soft dist yields to a hard constraint.
    begin
      automatic GateSoft gs = new;
      gs.x.rand_mode(0);
      gs.x.rand_mode(1);
      repeat (20) begin
        ok = gs.randomize();
        `checkd(ok, 1);
        `checkd(gs.x, 5);
      end
    end
    // A frozen value outside a soft dist drops the dist.
    begin
      automatic FrozenSoft fs = new;
      fs.x.rand_mode(0);
      fs.x = 50;
      fs.y = 120;
      ok = fs.randomize();
      `checkd(ok, 1);
      `checkd(fs.x, 50);
      `checkd(fs.y < 100, 1);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

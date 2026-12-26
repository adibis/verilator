// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2026 Antmicro
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define checkinrange(gotv,minv,maxv) do if (((minv) > (gotv)) || ((maxv) < (gotv))) begin $write("%%Error: %s:%0d: got=%0d min=%0d max=%0d\n", `__FILE__,`__LINE__, (gotv), (minv), (maxv)); `stop; end while(0);
// verilog_format: on

typedef enum bit [3:0] {
  ONE,
  TWO,
  THREE,
  FOUR,
  FIVE
} enum_t;

class withConstraint;
  rand enum_t e;

  constraint c {e != ONE;}
endclass

class withoutConstraint;
  rand enum_t e;
  rand enum_t f;
endclass

// Next and prev by a random step, of a state and of a solved enum (IEEE 1800-2023 6.19.5.3)
class withStep;
  rand int unsigned x;
  rand int y;
  rand enum_t re;
  rand enum_t rn;
  rand enum_t rp;
  enum_t ne = FOUR;

  constraint c {
    x < 20;
    y == int'(ne.next(x));
    rn == re.next(x);
    rp == re.prev(x);
  }
endclass

module t;
  withConstraint wc;
  withoutConstraint woc;

  initial begin
    automatic withStep ws = new;
    automatic int rand_result;
    automatic int wraps = 0;
    repeat (20) begin
      rand_result = ws.randomize();
      `checkd(rand_result, 1);
      `checkd(ws.y, int'(ws.ne.next(ws.x)));
      `checkd(ws.rn, ws.re.next(ws.x));
      `checkd(ws.rp, ws.re.prev(ws.x));
      if (ws.x >= 5) wraps++;
    end
    if (wraps == 0) `stop;
    rand_result = ws.randomize() with {
      re == FIVE;
      rn == TWO;
    };
    `checkd(rand_result, 1);
    `checkd(ws.x % 5, 2);
  end

  initial begin
    int rand_result;
    wc = new;
    woc = new;

    repeat (20) begin
      rand_result = wc.randomize();
      `checkd(rand_result, 1);
      `checkinrange(int'(wc.e), int'(TWO), int'(FIVE));

      rand_result = woc.randomize();
      `checkd(rand_result, 1);
      `checkinrange(int'(woc.e), int'(ONE), int'(FIVE));

      rand_result = (wc.randomize() with {e != TWO;});
      `checkd(rand_result, 1);
      `checkinrange(int'(wc.e), int'(THREE), int'(FIVE));

      rand_result = (woc.randomize() with {e != ONE;});
      `checkd(rand_result, 1);
      `checkinrange(int'(woc.e), int'(TWO), int'(FIVE));
      `checkinrange(int'(woc.f), int'(ONE), int'(FIVE));

      rand_result = (woc.randomize() with {
        e != ONE;
        f != ONE;
      });
      `checkd(rand_result, 1);
      `checkinrange(int'(woc.e), int'(TWO), int'(FIVE));
      `checkinrange(int'(woc.f), int'(TWO), int'(FIVE));
    end

    $write("*-* all finished *-*\n");
    $finish;
  end
endmodule

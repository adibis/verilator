// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// Check that an enum value is one of the valid members
`define check_enum_color(gotv) \
  if ((gotv) !== RED && (gotv) !== GREEN && (gotv) !== BLUE) begin \
    $write("%%Error: %s:%0d: invalid color=%0d\n", `__FILE__, `__LINE__, (gotv)); \
    `stop; \
  end

`define check_enum_state(gotv) \
  if ((gotv) !== IDLE && (gotv) !== RUN && (gotv) !== STOP) begin \
    $write("%%Error: %s:%0d: invalid state=%0d\n", `__FILE__, `__LINE__, (gotv)); \
    `stop; \
  end

module t;

  typedef enum logic [1:0] {
    RED = 2'd0,
    GREEN = 2'd1,
    BLUE = 2'd2
  } color_e;

  typedef enum logic [2:0] {
    IDLE = 3'd0,
    RUN = 3'd3,
    STOP = 3'd5
  } state_e;

  class InnerObj;
    rand color_e color;
    rand state_e state;
  endclass

  class OuterObj;
    rand InnerObj inner;

    function new();
      inner = new();
    endfunction
  endclass

  // Nested: TopObj -> MiddleObj -> InnerObj
  class MiddleObj;
    rand InnerObj inner;

    function new();
      inner = new();
    endfunction
  endclass

  class TopObj;
    rand MiddleObj mid;

    function new();
      mid = new();
    endfunction
  endclass

  class OuterCons;
    rand InnerObj inner;
    constraint c_inner {
      inner.color != RED;
      inner.state != IDLE;
    }

    function new();
      inner = new();
    endfunction
  endclass

  typedef enum bit [32:0] {
    W0 = 33'h1,
    W1 = 33'h100000005,
    W2 = 33'h1fffffffe
  } wide_e;

  class WideInner;
    rand wide_e w;
  endclass

  class WideCons;
    rand WideInner inner;
    constraint c_inner {inner.w != W0;}

    function new();
      inner = new();
    endfunction
  endclass

  typedef enum logic [1:0] {
    X0 = 2'b00,
    X1 = 2'b1x,
    X2 = 2'b10
  } xz_e;

  class XzInner;
    rand xz_e x;
  endclass

  // A random value is two-state, so an item with an X bit is never chosen
  class XzCons;
    rand xz_e top;
    rand XzInner inner;
    constraint c {
      top != X0;
      inner.x != X0;
    }

    function new();
      inner = new();
    endfunction
  endclass

  typedef enum logic [1:0] {
    Y0 = 2'b1x,
    Y1 = 2'bz0
  } allxz_e;

  // No two-state value equals an item with X or Z bits
  class AllXzCons;
    rand allxz_e e;
    constraint c {
      e != 2'b11;
      e != 2'b01;
    }
  endclass

  class HandleArrayCons;
    rand MiddleObj h[2];
    constraint c {
      h[1].inner.color != GREEN;
      h[1].inner.color != BLUE;
    }

    function new();
      foreach (h[i]) h[i] = new();
    endfunction
  endclass

  class TopCons;
    rand MiddleObj mid;
    rand bit [3:0] other;
    constraint c_mid {
      mid.inner.color != GREEN;
      other > 2;
    }

    function new();
      mid = new();
    endfunction
  endclass

  initial begin
    int randomize_result;
    OuterObj obj;
    TopObj top;
    obj = new();
    top = new();

    // Test direct sub-object enum (one level deep)
    repeat (20) begin
      randomize_result = obj.randomize();
      `checkd(randomize_result, 1);
      `check_enum_color(obj.inner.color)
      `check_enum_state(obj.inner.state)
    end

    // Test nested sub-object enum (two levels deep)
    repeat (20) begin
      randomize_result = top.randomize();
      `checkd(randomize_result, 1);
      `check_enum_color(top.mid.inner.color)
      `check_enum_state(top.mid.inner.state)
    end

    begin
      automatic OuterCons ocons = new();
      automatic TopCons tcons = new();
      automatic bit [3:0] seenColor = 0;
      automatic bit [7:0] seenState = 0;
      repeat (40) begin
        randomize_result = ocons.randomize();
        `checkd(randomize_result, 1);
        `check_enum_color(ocons.inner.color)
        `check_enum_state(ocons.inner.state)
        `checkd(ocons.inner.color == RED, 0);
        `checkd(ocons.inner.state == IDLE, 0);
        seenColor[ocons.inner.color] = 1;
        seenState[ocons.inner.state] = 1;
      end
      `checkd(seenColor, 4'b0110);
      `checkd(seenState, 8'b101000);
      seenColor = 0;
      repeat (40) begin
        randomize_result = tcons.randomize();
        `checkd(randomize_result, 1);
        `check_enum_color(tcons.mid.inner.color)
        `checkd(tcons.mid.inner.color == GREEN, 0);
        `checkd(tcons.other > 2, 1);
        seenColor[tcons.mid.inner.color] = 1;
      end
      `checkd(seenColor, 4'b0101);
    end

    begin
      automatic WideCons wcons = new();
      automatic bit seenW1 = 0;
      automatic bit seenW2 = 0;
      repeat (40) begin
        randomize_result = wcons.randomize();
        `checkd(randomize_result, 1);
        if (wcons.inner.w == W1) seenW1 = 1;
        else if (wcons.inner.w == W2) seenW2 = 1;
        else begin
          $write("%%Error: %s:%0d: invalid wide=%0h\n", `__FILE__, `__LINE__, wcons.inner.w);
          `stop;
        end
      end
      `checkd(seenW1, 1);
      `checkd(seenW2, 1);
    end

    begin
      automatic XzCons xcons = new();
      repeat (10) begin
        randomize_result = xcons.randomize();
        `checkd(randomize_result, 1);
        `checkd(xcons.top === X2, 1);
        `checkd(xcons.inner.x === X2, 1);
      end
    end

    begin
      automatic AllXzCons acons = new();
      repeat (5) begin
        randomize_result = acons.randomize();
        `checkd(randomize_result, 0);
      end
    end

    begin
      automatic HandleArrayCons hcons = new();
      repeat (10) begin
        randomize_result = hcons.randomize();
        `checkd(randomize_result, 1);
        `checkd(hcons.h[1].inner.color != GREEN && hcons.h[1].inner.color != BLUE, 1);
      end
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end

endmodule

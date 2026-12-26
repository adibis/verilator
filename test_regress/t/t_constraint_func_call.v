// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define check_range(gotv,minv,maxv) do if ((gotv) < (minv) || (gotv) > (maxv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d-%0d\n", `__FILE__,`__LINE__, (gotv), (minv), (maxv)); `stop; end while(0);
// verilog_format: on

class FuncConstraintTest;
  rand bit [7:0] value;
  rand bit [7:0] mask;

  function bit [7:0] get_min_value(bit [7:0] m);
    return m & 8'hF0;
  endfunction

  function bit [7:0] get_max_value(bit [7:0] m);
    return m | 8'h0F;
  endfunction

  constraint func_con {
    mask inside {[8'h10 : 8'hF0]};
    value >= get_min_value(mask);
    value <= get_max_value(mask);
  }

  function new();
  endfunction
endclass

typedef struct {rand bit [7:0] y;} func_in_t;
typedef struct {rand func_in_t in;} func_out_t;

// Struct arguments picked by a condition, computed before the solve or solved
class FuncCondArgTest;
  rand func_in_t a, b, c;
  rand func_in_t arr[2];
  rand func_out_t p, q;
  rand bit [7:0] z, zn, za, zp;
  rand bit [7:0] zr, zrn, zra, zrp;
  bit s1, s2;
  rand bit r1, r2;

  function bit [7:0] get_y(func_in_t v);
    return v.y;
  endfunction

  function bit [7:0] get_in_y(func_out_t v);
    return v.in.y;
  endfunction

  constraint cond_con {
    z == get_y(s1 ? a : b);
    zn == get_y(s1 ? a : (s2 ? b : c));
    za == get_y(s1 ? arr[0] : arr[1]);
    zp == get_in_y(s1 ? p : q);
  }

  constraint rand_cond_con {
    zr == get_y(r1 ? a : b);
    zrn == get_y(r1 ? a : (s2 ? b : c));
    zra == get_y(r1 ? arr[0] : arr[1]);
    zrp == get_in_y(r2 ? p : q);
  }
endclass

module t;
  FuncConstraintTest fct;
  int rand_ok;
  bit [7:0] min_val;
  bit [7:0] max_val;

  initial begin
    fct = new();

    repeat (10) begin
      rand_ok = fct.randomize();
      `checkd(rand_ok, 1)

      `check_range(fct.mask, 8'h10, 8'hF0)

      min_val = fct.get_min_value(fct.mask);
      max_val = fct.get_max_value(fct.mask);
      `check_range(fct.value, min_val, max_val)
    end

    begin
      automatic FuncCondArgTest fca = new;
      for (int i = 0; i < 8; ++i) begin
        fca.s1 = i[0];
        fca.s2 = i[1];
        rand_ok = fca.randomize();
        `checkd(rand_ok, 1)
        `checkd(fca.z, fca.s1 ? fca.a.y : fca.b.y)
        `checkd(fca.zn, fca.s1 ? fca.a.y : fca.s2 ? fca.b.y : fca.c.y)
        `checkd(fca.za, fca.s1 ? fca.arr[0].y : fca.arr[1].y)
        `checkd(fca.zp, fca.s1 ? fca.p.in.y : fca.q.in.y)
        `checkd(fca.zr, fca.r1 ? fca.a.y : fca.b.y)
        `checkd(fca.zrn, fca.r1 ? fca.a.y : fca.s2 ? fca.b.y : fca.c.y)
        `checkd(fca.zra, fca.r1 ? fca.arr[0].y : fca.arr[1].y)
        `checkd(fca.zrp, fca.r2 ? fca.p.in.y : fca.q.in.y)
      end
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

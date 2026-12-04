// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0)
// verilog_format: on

class Base;
  rand bit [6:0] y;
  constraint c_base {y == 7'd85;}
endclass

class Item extends Base;
  rand bit [4:0] x;
  constraint c_x {x == 5'd19;}
  static constraint c_static {x != 5'd1;}
endclass

class Holder;
  Item items[3:1];
  function new();
    foreach (items[i]) items[i] = new;
  endfunction
  task disable_two();
    items[2].c_x.constraint_mode(0);
  endtask
  function int mode_of(int i);
    return items[i].c_x.constraint_mode();
  endfunction
endclass

module t;
  initial begin
    begin : fixed_array
      automatic Item arr[3];
      automatic int ok;
      automatic int seen19 = 0;
      foreach (arr[i]) arr[i] = new;
      `checkd(arr[1].c_x.constraint_mode(), 1);
      arr[1].c_x.constraint_mode(0);
      `checkd(arr[1].c_x.constraint_mode(), 0);
      `checkd(arr[0].c_x.constraint_mode(), 1);
      `checkd(arr[1].c_base.constraint_mode(), 1);
      `checkd(arr[1].c_static.constraint_mode(), 1);
      repeat (20) begin
        ok = arr[1].randomize();
        `checkd(ok, 1);
        if (arr[1].x == 5'd19) ++seen19;
        `checkd(arr[1].y, 7'd85);
      end
      if (seen19 == 20) `stop;
      ok = arr[0].randomize();
      `checkd(ok, 1);
      `checkd(arr[0].x, 5'd19);
    end
    begin : variable_index
      automatic Item arr[];
      automatic int idx = $urandom_range(2, 2);
      arr = new[4];
      foreach (arr[i]) arr[i] = new;
      arr[idx].c_base.constraint_mode(0);
      `checkd(arr[idx].c_base.constraint_mode(), 0);
      `checkd(arr[idx - 1].c_base.constraint_mode(), 1);
    end
    begin : queue_and_assoc
      automatic Item q[$];
      automatic Item aa[int];
      automatic Item tmp;
      repeat (2) begin
        tmp = new;
        q.push_back(tmp);
      end
      aa[-5] = new;
      aa[7] = new;
      q[1].c_x.constraint_mode(0);
      aa[7].c_x.constraint_mode(0);
      `checkd(q[1].c_x.constraint_mode(), 0);
      `checkd(q[0].c_x.constraint_mode(), 1);
      `checkd(aa[7].c_x.constraint_mode(), 0);
      `checkd(aa[-5].c_x.constraint_mode(), 1);
    end
    begin : multi_dim
      automatic Item md[2][3:1];
      foreach (md[i, j]) md[i][j] = new;
      md[1][2].c_x.constraint_mode(0);
      `checkd(md[1][2].c_x.constraint_mode(), 0);
      `checkd(md[0][2].c_x.constraint_mode(), 1);
      `checkd(md[1][3].c_x.constraint_mode(), 1);
    end
    begin : member_array
      automatic Holder h = new;
      h.disable_two();
      `checkd(h.mode_of(2), 0);
      `checkd(h.mode_of(3), 1);
      `checkd(h.items[2].c_x.constraint_mode(), 0);
      h.items[3].c_x.constraint_mode(0);
      `checkd(h.mode_of(3), 0);
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

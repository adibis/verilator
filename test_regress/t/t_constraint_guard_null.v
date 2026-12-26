// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class Item;
  bit [6:0] val;
  Item next;
  function new(bit [6:0] v);
    val = v;
  endfunction
  function bit [6:0] get();
    return val;
  endfunction
endclass

// A guard keeps the members of a null handle it tests unread (IEEE 1800-2023 18.5.12)
class Guards;
  Item h;
  Item g;
  Item items[3];
  int mode = 2;
  rand bit [6:0] x[15];
  rand bit [2:0] y;
  rand bit [6:0] d[3];
  rand bit [6:0] df[3];
  function bit [6:0] valOf(Item i);
    return i.val;
  endfunction
  constraint c_if {if (h != null) x[0] == h.val;}
  constraint c_implication {h != null -> x[1] == h.val;}
  constraint c_and {if (mode == 2 && h != null) x[2] == h.val;}
  constraint c_rand_and {if (y > 3 && h != null) x[3] == h.val;}
  constraint c_nested {
    if (h != null) {
      if (h.next != null) x[4] == h.next.val;
    }
  }
  constraint c_not {if (!(null == h)) x[5] == h.get();}
  constraint c_else {
    if (y < 5 || h === null) {
    } else {
      x[6] == h.val;
    }
  }
  constraint c_two {if (h != null && g !== null) x[7] == h.val + g.val;}
  constraint c_foreach {foreach (items[i]) if (items[i] != null) x[8] > items[i].val;}
  constraint c_handle {if (h) x[9] == h.val;}
  constraint c_soft_implication {soft h != null -> x[10] == h.val;}
  constraint c_implication_chain {h != null -> h.next != null -> x[11] == h.next.val;}
  constraint c_call {if (h != null) x[12] == valOf(h);}
  constraint c_if_else {
    if (h != null) {
      x[13] == h.val;
    } else {
      x[13] == 3;
    }
  }
  constraint c_unused {if (g != null && h != null) x[14] == h.val;}
  constraint c_empty {
    if (h != null) {
      if (h.next != null) {
      }
    }
  }
  // A guard keeps the dist weights of a null handle it tests unread
  constraint c_dist_if {if (h != null) d[0] dist {1 := h.val, 2 := 1};}
  constraint c_dist_implication {h != null -> d[1] dist {1 := h.val, [2:3] :/ 1};}
  constraint c_dist_else {
    if (h == null) {
      d[2] == 5;
    } else {
      d[2] dist {1 := h.val, 2 := 1};
    }
  }
  constraint c_dist_foreach {
    foreach (items[i]) if (items[i] != null) df[i] dist {1 := items[i].val, 2 := 1};
  }
endclass

module t;
  initial begin
    automatic Guards c = new;
    int randomize_result;
    c.items[0] = new(5);
    c.items[2] = new(99);
    randomize_result = c.randomize();
    `checkd(randomize_result, 1);
    `checkd(c.x[8] > 99, 1'b1);
    `checkd(c.x[13], 3);
    `checkd(c.d[2], 5);
    `checkd(c.df[0] inside {1, 2}, 1'b1);
    `checkd(c.df[2] inside {1, 2}, 1'b1);
    c.h = new(37);
    repeat (20) begin
      randomize_result = c.randomize();
      `checkd(randomize_result, 1);
      `checkd(c.x[0], 37);
      `checkd(c.x[1], 37);
      `checkd(c.x[2], 37);
      if (c.y > 3) `checkd(c.x[3], 37);
      `checkd(c.x[5], 37);
      if (c.y >= 5) `checkd(c.x[6], 37);
      `checkd(c.x[9], 37);
      `checkd(c.x[10], 37);
      `checkd(c.x[12], 37);
      `checkd(c.x[13], 37);
      `checkd(c.d[0] inside {1, 2}, 1'b1);
      `checkd(c.d[1] inside {[1:3]}, 1'b1);
      `checkd(c.d[2] inside {1, 2}, 1'b1);
    end
    c.h.next = new(45);
    c.g = new(44);
    randomize_result = c.randomize();
    `checkd(randomize_result, 1);
    `checkd(c.x[4], 45);
    `checkd(c.x[7], 81);
    `checkd(c.x[11], 45);
    `checkd(c.x[14], 37);
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

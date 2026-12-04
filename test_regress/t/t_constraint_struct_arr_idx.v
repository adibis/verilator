// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

typedef struct {bit [3:0] tag;} TagStruct;

class NestedStructMember;
  rand int idx;
  rand TagStruct arr[4];
  constraint c_idx {idx inside {[0 : 3]};}
  constraint c {arr[idx].tag == 4'h5;}
endclass

typedef struct {
  bit signed [6:0] s;
  logic [64:0] w;
} Wide;
typedef struct {Wide in;} Outer;

class DescNested;
  rand bit [2:0] idx;
  rand Outer arr[5:1];
  constraint c_idx {idx inside {[1 : 5]};}
  constraint c {
    arr[idx].in.s == -7'sd5;
    arr[idx].in.w == 65'h1_0000_0000_0000_0003;
  }
endclass

typedef struct {bit [7:0] v;} Byte;

class Holder;
  rand Byte arr[3][4];
endclass

class Handle;
  rand bit [1:0] idx;
  rand Holder h = new;
  constraint c {h.arr[2][idx].v == 8'h3c;}
endclass

class Tbl;
  Byte t[4];
endclass

class Guarded;
  Tbl hp[2];
  bit st = 1;
  rand bit [1:0] idx;
  constraint c {
    if (st) {
      foreach (hp[k]) if (hp[k] != null) hp[k].t[idx].v == 8'h3c; else idx != 2'(k);
    } else idx == 2'd0;
  }
endclass

class OutOfRange;
  rand bit [2:0] idx;
  rand Byte arr[4:1];
endclass

class StateOutOfRange;
  rand bit [2:0] idx;
  Byte arr[5];
  constraint c {arr[idx].v == 8'h20;}
  function new;
    foreach (arr[i]) arr[i].v = 8'(i + 8'h20);
  endfunction
endclass

typedef struct {
  bit [4:0] x;
  bit [6:0] y;
} Link;

class Chain;
  rand bit [4:0] idx;
  rand Link arr[32];
  constraint c {arr[arr[arr[idx].x].x].y == 7'd3;}
endclass

class Reduce;
  rand bit [3:0] ix[3];
  rand Byte arr[16];
  constraint c {
    foreach (ix[k]) arr[ix[k]].v != 8'd0;
    ix.sum() with (int'(arr[item].v)) == 30;
  }
endclass

module t;
  initial begin
    int ok;
    begin
      NestedStructMember ns_obj;
      ns_obj = new;
      ok = ns_obj.randomize();
      `checkd(ok, 1);
      `checkd(ns_obj.arr[ns_obj.idx].tag, 4'h5);
    end
    begin
      DescNested o;
      int seen[int];
      o = new;
      repeat (30) begin
        ok = o.randomize();
        `checkd(ok, 1);
        `checkd(o.arr[o.idx].in.s, -7'sd5);
        `checkd(o.arr[o.idx].in.w, 65'h1_0000_0000_0000_0003);
        seen[int'(o.idx)] = 1;
      end
      `checkd(seen.size() > 1, 1);
    end
    begin
      Handle o;
      o = new;
      repeat (5) begin
        ok = o.randomize();
        `checkd(ok, 1);
        `checkd(o.h.arr[2][o.idx].v, 8'h3c);
      end
    end
    begin
      Guarded o;
      o = new;
      ok = o.randomize();
      `checkd(ok, 1);
      `checkd(o.idx > 1, 1);
      o.hp[0] = new;
      o.hp[0].t[2].v = 8'h3c;
      ok = o.randomize();
      `checkd(ok, 1);
      `checkd(o.idx, 2);
    end
    begin
      OutOfRange o;
      bit [7:0] expv;
      o = new;
      // An out-of-range index selects what a procedural read of it gives
      for (int c = 0; c < 8; ++c) begin
        foreach (o.arr[k]) o.arr[k].v = 8'(k + 8'h40);
        o.idx = 3'(c);
        expv = o.arr[o.idx].v;
        o.arr.rand_mode(0);
        ok = o.randomize() with {idx == 3'(c); arr[idx].v == expv;};
        `checkd(ok, 1);
        ok = o.randomize() with {idx == 3'(c); arr[idx].v == expv + 8'd1;};
        `checkd(ok, 0);
        o.arr.rand_mode(1);
        ok = o.randomize() with {idx == 3'(c); arr[idx].v == 8'h77;};
        `checkd(ok, 1);
        `checkd(o.arr[o.idx].v, 8'h77);
      end
    end
    begin
      StateOutOfRange o;
      int seen[int];
      o = new;
      repeat (40) begin
        ok = o.randomize();
        `checkd(ok, 1);
        `checkd(o.arr[o.idx].v, 8'h20);
        seen[int'(o.idx)] = 1;
      end
      `checkd(seen.size() > 1, 1);
    end
    begin
      Chain o;
      o = new;
      repeat (10) begin
        ok = o.randomize();
        `checkd(ok, 1);
        `checkd(o.arr[o.arr[o.arr[o.idx].x].x].y, 7'd3);
      end
    end
    begin
      Reduce o;
      o = new;
      repeat (10) begin
        ok = o.randomize();
        `checkd(ok, 1);
        foreach (o.ix[k]) `checkd(o.arr[o.ix[k]].v != 8'd0, 1);
        `checkd(o.ix.sum() with (int'(o.arr[item].v)), 30);
      end
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

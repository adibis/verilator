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
  rand bit [6:0] x;
  rand bit [64:0] wide;
endclass

class Cls;
  rand int idx;
  rand bit [2:0] sel;
  rand bit en;
  rand Item h[3:1];
  rand Item g[2:6];
  rand bit [6:0] probe;
  rand bit [6:0] q;
  rand bit [64:0] w;
  constraint c_range {
    idx inside {[1 : 3]};
    sel inside {[2 : 6]};
  }
  constraint c_elem {
    probe == h[idx].x;
    w == h[idx].wide;
  }
  constraint c_target {
    g[sel].x == 7'd77;
    en -> q == g[sel].x + h[idx].x;
  }
  function new();
    foreach (h[i]) h[i] = new;
    foreach (g[i]) g[i] = new;
  endfunction
endclass

class Oob;
  rand int idx;
  rand bit [1:0] narrow;
  rand bit c;
  rand bit sel;
  rand bit [3:0] y;
  rand Item h[3];
  rand bit [6:0] probe;
  bit force_past;
  constraint c_elem {
    foreach (h[i]) h[i].x == 7'(i + 1);
    probe == h[idx].x;
  }
  constraint c_past {
    force_past -> narrow == 3;
    c -> h[narrow].x == 1;
    sel ? (h[narrow].x == 2) : (y == 4'd5);
  }
  function new();
    foreach (h[i]) h[i] = new;
  endfunction
endclass

class ItemM;
  rand bit [6:0] x;
endclass

class ItemB;
  rand bit [6:0] x;
endclass

class ItemD extends ItemB;
  rand bit [6:0] y;
endclass

class ItemU;
  rand bit [6:0] arr[2];
endclass

// Forms that keep the current lowering; the constraint is never enabled
class Kept;
  rand bit [1:0] idx;
  rand bit [4:0] bigIdx;
  rand bit [6:0] p;
  bit [1:0] st;
  rand Item h[3];
  rand Item hr[3];
  rand ItemM hm[3];
  rand ItemB hb[3];
  rand ItemU hu[3];
  rand Item hd[3:1];
  rand Item hbig[17];
  Item s[3];
  constraint c_kept {
    p == hr[idx].x;
    p == hm[idx].x;
    p == hb[idx].x;
    p == hu[idx].arr[1];
    p == hd[idx + 2'd1].x;
    p == hbig[bigIdx].x;
    p == s[idx].x;
    p == h[st].x;
    unique {h[idx].x, p};
  }
  function new();
    foreach (h[i]) begin
      h[i] = new;
      hr[i] = new;
      hm[i] = new;
      hb[i] = new;
      hu[i] = new;
      s[i] = new;
    end
    foreach (hd[i]) hd[i] = new;
    foreach (hbig[i]) hbig[i] = new;
  endfunction
endclass

class Key;
  rand bit [1:0] v;
endclass

class KeyIndex;
  rand Key k;
  rand Item h[4];
  rand Item h2[4];
  rand bit [1:0] idx;
  rand bit [6:0] v;
  constraint c_key {
    foreach (h[i]) h[i].x == 7'(i + 1);
    v == h[k.v].x;
  }
  constraint c_nested {v == h[h2[idx].x[1:0]].x;}
  function new();
    k = new;
    foreach (h[i]) begin
      h[i] = new;
      h2[i] = new;
    end
  endfunction
endclass

class Exact;
  rand bit [1:0] i;
  rand bit [6:0] v;
  rand Item h[4];
  constraint c_exact {
    foreach (h[j]) h[j].x == 7'(j + 4);
    v == h[i].x;
  }
  function new();
    foreach (h[j]) h[j] = new;
  endfunction
endclass

class Guarded;
  rand int idx;
  rand bit [6:0] v;
  rand bit r;
  rand bit [6:0] w;
  bit c0;
  rand Item h[4];
  constraint c_guarded {
    idx == 5;
    (c0 ? h[idx].x : 7'd5) == v;
    r -> (w == (c0 ? h[idx].x : 7'd7));
    w inside {(c0 ? h[idx].x : 7'd7), 7'd8};
    !(idx < 4 && h[idx].x == 7'd3);
    idx >= 4 || h[idx].x == 7'd3;
  }
  constraint c_rand_cond {v == (r ? h[idx].x : 7'd5);}
  function new();
    foreach (h[i]) h[i] = new;
  endfunction
endclass

class Cfg;
  int nr;
endclass

// A state member of an element chosen by a random index, directly or through a call
class Picker;
  Cfg arr[2];
  rand bit r;
  rand bit s;
  function Cfg pick(bit i);
    return arr[i];
  endfunction
  constraint c_pick {pick(r).nr == 4;}
  constraint c_direct {arr[s].nr == 4;}
  function new();
    foreach (arr[i]) arr[i] = new;
    arr[0].nr = 0;
    arr[1].nr = 4;
  endfunction
endclass

class PickerHolder;
  rand Picker m;
  rand bit [3:0] v;
  constraint c_v {v < 5;}
  function new();
    m = new;
  endfunction
endclass

class Val;
  rand bit [6:0] x;
endclass

// A rand member of an element of a non-rand array, whose objects are not randomized
class ValPicker;
  Val items[3];
  rand bit [1:0] r;
  rand bit [1:0] s;
  function Val get(bit [1:0] i);
    return items[i];
  endfunction
  constraint c_get {get(r).x == 7'd2;}
  constraint c_direct {items[s].x == 7'd1;}
  function new();
    foreach (items[i]) begin
      items[i] = new;
      items[i].x = 7'(i);
    end
  endfunction
endclass

// The element is returned by a call with a random argument
class CallElem;
  rand Item h[2];
  rand bit r;
  function Item get(bit i);
    return h[i];
  endfunction
  constraint c_call {get(r).x == 7'd5;}
  function new();
    foreach (h[i]) h[i] = new;
  endfunction
endclass

module t;
  initial begin
    automatic Guarded g = new;
    automatic int randomize_result;
    repeat (10) begin
      randomize_result = g.randomize();
      `checkd(randomize_result, 1);
      `checkd(g.v, 5);
      `checkd(g.r, 0);
      if (g.w != 7 && g.w != 8) `stop;
    end
    g.c0 = 1;
    randomize_result = g.randomize();
    `checkd(randomize_result, 0);
  end

  initial begin
    automatic KeyIndex ki = new;
    automatic int randomize_result;
    ki.c_key.constraint_mode(0);
    ki.c_nested.constraint_mode(0);
    randomize_result = ki.randomize();
    `checkd(randomize_result, 1);
  end

  initial begin
    automatic Kept k = new;
    automatic Exact e = new;
    automatic int randomize_result;
    k.c_kept.constraint_mode(0);
    k.hr.rand_mode(0);
    k.hr.rand_mode(1);
    k.hm[0].x.rand_mode(1);
    randomize_result = k.randomize();
    `checkd(randomize_result, 1);
    for (int j = 0; j < 4; ++j) begin
      randomize_result = e.randomize() with {i == 2'(j);};
      `checkd(randomize_result, 1);
      `checkd(e.v, 7'(j) + 7'd4);
    end
  end

  initial begin
    automatic Oob o = new;
    automatic int seenIdx[int];
    automatic int randomize_result;
    repeat (40) begin
      randomize_result = o.randomize();
      `checkd(randomize_result, 1);
      `checkd(o.idx >= 0 && o.idx < 3, 1);
      `checkd(o.probe, 7'(o.idx) + 7'd1);
      seenIdx[o.idx] = 1;
    end
    if (seenIdx.num() < 2) `stop;
    o.force_past = 1;
    repeat (10) begin
      randomize_result = o.randomize();
      `checkd(randomize_result, 1);
      `checkd(o.c, 0);
      `checkd(o.sel, 0);
      `checkd(o.y, 5);
    end
    randomize_result = o.randomize() with {!(h[narrow].x == 7'd9);};
    `checkd(randomize_result, 0);
  end

  initial begin
    automatic Cls c = new;
    automatic int seenIdx[int];
    automatic int seenSel[int];
    automatic int seenEn = 0;
    automatic int randomize_result;
    repeat (40) begin
      randomize_result = c.randomize();
      `checkd(randomize_result, 1);
      `checkd(c.probe, c.h[c.idx].x);
      `checkd(c.w, c.h[c.idx].wide);
      `checkd(c.g[c.sel].x, 77);
      if (c.en) begin
        `checkd(c.q, 7'd77 + c.probe);
        ++seenEn;
      end
      seenIdx[c.idx] = 1;
      seenSel[int'(c.sel)] = 1;
    end
    if (seenIdx.num() < 2) `stop;
    if (seenSel.num() < 3) `stop;
    if (seenEn == 0) `stop;

    c.c_elem.constraint_mode(0);
    randomize_result = c.randomize();
    `checkd(randomize_result, 1);
    c.c_elem.constraint_mode(1);

    repeat (10) begin
      randomize_result = c.randomize() with {probe == h[idx].x + 1;};
      `checkd(randomize_result, 0);
      randomize_result = c.randomize() with {
        idx == 2;
        h[idx].x == 7'd5;
      };
      `checkd(randomize_result, 1);
      `checkd(c.h[2].x, 5);
      `checkd(c.probe, 5);
    end

    // Constructed after the checks above, so that their random stream is unchanged
    begin
      automatic CallElem ce = new;
      automatic int seenR[int];
      repeat (16) begin
        randomize_result = ce.randomize();
        `checkd(randomize_result, 1);
        `checkd(ce.h[ce.r].x, 5);
        seenR[int'(ce.r)] = 1;
      end
      if (seenR.num() < 2) `stop;
    end

    begin
      automatic PickerHolder ph = new;
      repeat (8) begin
        randomize_result = ph.randomize();
        `checkd(randomize_result, 1);
        `checkd(ph.m.r, 1);
        `checkd(ph.m.s, 1);
        if (ph.v >= 5) `stop;
        randomize_result = ph.m.randomize();
        `checkd(randomize_result, 1);
        `checkd(ph.m.r, 1);
        `checkd(ph.m.s, 1);
      end
      ph.m.arr[1].nr = 3;
      randomize_result = ph.randomize();
      `checkd(randomize_result, 0);
    end

    begin
      automatic ValPicker vp = new;
      repeat (8) begin
        randomize_result = vp.randomize();
        `checkd(randomize_result, 1);
        `checkd(vp.r, 2);
        `checkd(vp.s, 1);
        foreach (vp.items[i]) `checkd(vp.items[i].x, 7'(i));
      end
      vp.items[2].x = 7'd5;
      randomize_result = vp.randomize();
      `checkd(randomize_result, 0);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

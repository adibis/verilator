// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2024 Antmicro Ltd
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define check_rand(cl, field, cond) \
begin \
  automatic longint prev_result; \
  automatic int ok; \
  if (!bit'(cl.randomize())) $stop; \
  prev_result = longint'(field); \
  if (!(cond)) $stop; \
  repeat(9) begin \
    longint result; \
    if (!bit'(cl.randomize())) $stop; \
    result = longint'(field); \
    if (!(cond)) $stop; \
    if (result != prev_result) ok = 1; \
    prev_result = result; \
  end \
  if (ok != 1) $stop; \
end
`define check_rand_min_count(cl, field, exp_val, min_count) \
begin \
  automatic longint prev_result; \
  automatic int ok, count = 0; \
  if (!bit'(cl.randomize())) $stop; \
  prev_result = longint'(field); \
  if (field == exp_val) count++; \
  repeat(99) begin \
    longint result; \
    if (!bit'(cl.randomize())) $stop; \
    result = longint'(field); \
    if (field == exp_val) count++; \
    if (result != prev_result) ok = 1; \
    prev_result = result; \
  end \
  if (ok != 1) $stop; \
  if (count < min_count) $stop; \
end
// verilog_format: on

class C;
  rand int x;
  int q[$] = {0, 0, 0, 0, 0};
  constraint fore {
    x < 7;
    foreach(q[i])
      x > i;
    foreach(q[i])  // loop again with the same index name
      x > i;
  };
endclass

class D;
  rand bit posit;
  rand int x;
  int o[$];  // empty
  int p[$] = {1};
  int q[$] = {0, 0, 0, 0, 0};
  constraint fore {
    if (posit == 1) {
      foreach(o[i]) o[i] > 0;
    }
    if (posit == 1) {
      foreach(p[i]) p[i] > 0;
    }
    if (posit == 1) {
      x < 7;
      foreach(q[i])
        x > i;
    } else {
      x > -3;
      foreach(q[i])
        x < i;
    }
  };
endclass

class E;
  typedef struct { rand bit [31:0]a; } cfg_t;
  rand cfg_t cfg[];

  function new();
    cfg = new [10];
  endfunction

  constraint e {
    foreach (cfg[i]) {
      // (i/2)*2 math is used to make sure we use i in array index and
      // not exceed table size
      solve cfg[(i/2)*2].a before cfg[(i/2)*2 + 1].a ;
      cfg[(i/2)*2 + 1].a != cfg[(i/2)*2].a;
    }
  }
endclass

class F;
  typedef struct { rand bit c; rand bit [7:0]d; }subcfg_t;
  typedef struct { subcfg_t subcfg[]; } cfg_t;
  rand cfg_t cfg[];
  rand bit b;

  function new();
    cfg = new [10];
    foreach (cfg[i]) begin
      cfg[i].subcfg = new [10];
    end
  endfunction

  constraint f {
    foreach (cfg[i]) {
      solve b before cfg[i].subcfg[0].d;
      cfg[i].subcfg[0].d[0] != b;
    }
  }
endclass

class G;
  typedef struct { rand bit [31:0]a; rand bit c; } cfg_t;
  rand cfg_t cfg[];
  rand bit b;

  function new();
    cfg = new [6];
  endfunction

  constraint g {
    foreach (cfg[i]) {
      solve b before cfg[i].a, cfg[i].c;

      b -> cfg[i].c == 1;
      b -> cfg[i].a == 0;
    }
  }
endclass

class H;
  rand integer a[];
  rand integer b;

  function new();
    a = new [6];
  endfunction

  constraint h {
    foreach (a[i]) {
      solve b before a[i];

      a[i] != b;
    }
  }
endclass

class I;
  rand int a;
  rand int arr[];
  constraint c1 {
    arr.size() == 5;
    foreach(arr[i]) {
      arr[i] inside {[10 : 200]};
    }
  }
  constraint c2 {
     a + arr.sum() == 200;
  }
endclass

class J;
  rand int a;
  rand int arr[];

  function new();
    arr = new [5];
  endfunction

  constraint c1 {
    foreach(arr[i]) {
      arr[i] inside {[10 : 200]};
    }
  }
  constraint c2 {
     a + arr.sum() == 200;
  }
endclass

class GQ;  // G with a queue
  typedef struct { rand bit [31:0]a; rand bit c; } cfg_t;
  rand cfg_t cfg[$];
  rand bit b;

  function new();
    cfg_t e = '{default: 0};
    repeat (6) cfg.push_back(e);
  endfunction

  constraint g {
    foreach (cfg[i]) {
      solve b before cfg[i].a, cfg[i].c;

      b -> cfg[i].c == 1;
      b -> cfg[i].a == 0;
    }
  }
endclass

class HQ;  // H with a queue
  rand integer a[$];
  rand integer b;

  function new();
    a = '{0, 0, 0, 0, 0, 0};
  endfunction

  constraint h {
    foreach (a[i]) {
      solve b before a[i];

      a[i] != b;
    }
  }
endclass

class K;  // foreach over a packed struct, which iterates its bits
  typedef struct packed {logic flag; logic [2:0] count;} value_t;
  rand value_t s;
  constraint k {
    foreach (s[i])
      if (i == 3) s[i] == 1;
  }
endclass

class L;  // foreach over fixed, associative and 2-D arrays, nested, and inside an array
  rand bit [3:0] fx[4];
  rand bit [3:0] am[int];
  rand bit [3:0] g2[2][3];
  rand bit [3:0] na[3];
  rand bit [3:0] nb[2];
  rand bit [3:0] x;
  bit [3:0] vals[] = '{3, 5, 9};

  function new();
    am[2] = 0;
    am[7] = 0;
  endfunction

  constraint l {
    foreach (fx[i]) fx[i] == 4'(i);
    foreach (am[k]) am[k] == 4'(k);
    foreach (g2[i, j]) g2[i][j] == 4'(i * 3 + j);
    foreach (na[i]) foreach (nb[j]) na[i] != nb[j];
    x inside {vals};
  }
endclass

module t;
  initial begin
    automatic C c = new;
    automatic D d = new;
    automatic E e = new;
    automatic F f = new;
    automatic G g = new;
    automatic H h = new;
    automatic I i = new;
    automatic J j = new;
    automatic GQ gq = new;
    automatic HQ hq = new;
    automatic K k = new;
    automatic L l = new;

    `check_rand(c, c.x, 4 < c.x && c.x < 7);
    `check_rand(d, d.posit, (d.posit ? 4 : -3) < d.x && d.x < (d.posit ? 7 : 0));
    foreach (e.cfg[i]) begin
      `check_rand(e, e.cfg[i].a, (e.cfg[(i/2)*2].a != e.cfg[(i/2)*2 + 1].a));
    end
    foreach (f.cfg[i]) begin
      `check_rand(f, f.cfg[i].subcfg[0].d, (f.cfg[i].subcfg[0].d[0] != f.b));
    end
    foreach (g.cfg[i]) begin
      `check_rand_min_count(g, g.cfg[i].a, 0, 14);
      if (g.b && (g.cfg[i].c != 1 || g.cfg[i].a != 0)) $stop;
    end
    foreach (h.a[i]) begin
      `check_rand(h, h.a[i], (h.a[i] != h.b));
    end
    `check_rand(i, i.a, (i.arr.sum() + i.a == 200));
    foreach (i.arr[it]) begin
        `check_rand(i, i.arr[it], (i.arr[it] inside {[10 : 200]}));
    end
    `check_rand(j, j.a, (j.arr.sum() + j.a == 200));
    foreach (j.arr[i]) begin
        `check_rand(j, j.arr[i], (j.arr[i] inside {[10 : 200]}));
    end
    foreach (gq.cfg[i]) begin
      `check_rand_min_count(gq, gq.cfg[i].a, 0, 14);
      if (gq.b && (gq.cfg[i].c != 1 || gq.cfg[i].a != 0)) $stop;
    end
    foreach (hq.a[i]) begin
      `check_rand(hq, hq.a[i], (hq.a[i] != hq.b));
    end
    `check_rand(k, k.s, k.s[3] == 1);
    repeat (4) begin
      if (l.randomize() != 1) $stop;
      foreach (l.fx[i]) if (l.fx[i] != 4'(i)) $stop;
      if (l.am[2] != 2 || l.am[7] != 7) $stop;
      foreach (l.g2[i, j]) if (l.g2[i][j] != 4'(i * 3 + j)) $stop;
      foreach (l.na[i]) foreach (l.nb[j]) if (l.na[i] == l.nb[j]) $stop;
      if (!(l.x inside {3, 5, 9})) $stop;
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

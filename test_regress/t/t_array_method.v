// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2019 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkh(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got='h%x exp='h%x\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define checkp(gotv,expv_s) do begin string gotv_s; gotv_s = $sformatf("%p", gotv); if ((gotv_s) != (expv_s)) begin $write("%%Error: %s:%0d:  got='%s' exp='%s'\n", `__FILE__,`__LINE__, (gotv_s), (expv_s)); `stop; end end while(0);
// verilog_format: on

// Arrays reached through a scope, for methods called on their slices
package array_method_pkg;
  int pq[$] = '{1, 2, 3, 4};
endpackage

class ArrayMethodBase;
  int bq[$] = '{1, 2, 3, 4};
endclass

class ArrayMethodDerived extends ArrayMethodBase;
  static int sq[4] = '{1, 2, 3, 4};
  bit [99:0] w[4] = '{100'd1, 100'd2, 100'd3, 100'd4};
  function int via_super();
    return super.bq[1:2].sum();
  endfunction
  function int via_this();
    return this.bq[2:3].sum();
  endfunction
  function int own();
    return bq[0:1].sum();
  endfunction
endclass

class ArrayMethodParam #(
    int W = 4
);
  static int sq[W];
  function new();
    foreach (sq[i]) sq[i] = i + 1;
  endfunction
endclass

interface array_method_ifc;
  int iq[$] = '{1, 2, 3, 4};
endinterface

module array_method_sub;
  int hq[$] = '{1, 2, 3, 4};
endmodule

module t;
  array_method_sub u_sub ();
  array_method_ifc u_ifc ();
  array_method_ifc u_ifcs[2] ();

  initial begin
    int q[5];
    int qv[$];  // Value returns
    int qi[$];  // Index returns
    int i;
    string v;

    q = '{1, 2, 2, 4, 3};
    `checkp(q, "'{'h1, 'h2, 'h2, 'h4, 'h3}");

    // NOT tested: with ... selectors

    q.sort;
    `checkp(q, "'{'h1, 'h2, 'h2, 'h3, 'h4}");
    q.sort with (item == 2);
    `checkp(q, "'{'h1, 'h3, 'h4, 'h2, 'h2}");
    q.sort(x) with (x == 3);
    `checkp(q, "'{'h1, 'h4, 'h2, 'h2, 'h3}");

    q.rsort;
    `checkp(q, "'{'h4, 'h3, 'h2, 'h2, 'h1}");
    q.rsort with (item == 2);
    `checkp(q, "'{'h2, 'h2, 'h4, 'h3, 'h1}");

    qv = q.unique;
    `checkp(qv, "'{'h2, 'h4, 'h3, 'h1}");
    qi = q.unique_index;
    qi.sort;
    `checkp(qi, "'{'h0, 'h2, 'h3, 'h4}");
    q.reverse;
    `checkp(q, "'{'h1, 'h3, 'h4, 'h2, 'h2}");
    q.shuffle();
    q.sort;
    `checkp(q, "'{'h1, 'h2, 'h2, 'h3, 'h4}");

    // These require an with clause or are illegal
    // TODO add a lint check that with clause is provided
    qv = q.find with (item == 2);
    `checkp(qv, "'{'h2, 'h2}");
    qv = q.find_first with (item == 2);
    `checkp(qv, "'{'h2}");
    qv = q.find_last with (item == 2);
    `checkp(qv, "'{'h2}");

    qv = q.find with (item == 20);
    `checkp(qv, "'{}");
    qv = q.find_first with (item == 20);
    `checkp(qv, "'{}");
    qv = q.find_last with (item == 20);
    `checkp(qv, "'{}");

    qi = q.find_index with (item == 2);
    qi.sort;
    `checkp(qi, "'{'h1, 'h2}");
    qi = q.find_first_index with (item == 2);
    `checkp(qi, "'{'h1}");
    qi = q.find_last_index with (item == 2);
    `checkp(qi, "'{'h2}");

    qi = q.find_index with (item == 20);
    qi.sort;
    `checkp(qi, "'{}");
    qi = q.find_first_index with (item == 20);
    `checkp(qi, "'{}");
    qi = q.find_last_index with (item == 20);
    `checkp(qi, "'{}");

    qv = q.min;
    `checkp(qv, "'{'h1}");
    qv = q.max;
    `checkp(qv, "'{'h4}");

    // Reduction methods

    i = q.sum;
    `checkh(i, 32'hc);
    i = q.product;
    `checkh(i, 32'h30);

    q = '{32'b1100, 32'b1010, 32'b1100, 32'b1010, 32'b1010};
    i = q.and;
    `checkh(i, 32'b1000);
    i = q.or;
    `checkh(i, 32'b1110);
    i = q.xor;
    `checkh(i, 32'ha);

    q = '{1, 2, 2, 4, 3};
    // `checkp(q, "'{1, 2, 2, 4, 3}");

    i = q.sum with (item + 1);
    `checkh(i, 32'h11);
    i = q.product with (item + 1);
    `checkh(i, 32'h168);

    q = '{32'b1100, 32'b1010, 32'b1100, 32'b1010, 32'b1010};
    i = q.and with (item + 1);
    `checkh(i, 32'b1001);
    i = q.or with (item + 1);
    `checkh(i, 32'b1111);
    i = q.xor with (item + 1);
    `checkh(i, 32'hb);

    // map method
    q = '{1, 2, 3, 4, 5};
    qv = q.map() with (item * 2);
    `checkp(qv, "'{'h2, 'h4, 'h6, 'h8, 'ha}");
    qv = q.map(x) with (x + x.index);
    `checkp(qv, "'{'h1, 'h3, 'h5, 'h7, 'h9}");

    // Original reproducer for #8827.
    begin
      bit [3:0] q[$];
      bit [3:0] v;
      bit [3:0] p;
      q = '{4'hF, 4'hF, 4'h1};
      v = q.sum();
      p = q.product();
      `checkh(q.sum(), 4'd15);
      `checkh(v, 4'd15);
      `checkh(q.sum() == 4'd15, 1'b1);
      `checkh($bits(q.sum()), 32'd4);
      `checkh(q.product(), 4'd1);
      `checkh(p, 4'd1);
    end

    // Methods that only read an array may be called on a slice of it (IEEE 1800-2023 7.12)
    begin
      automatic int fs[4] = '{1, 2, 3, 4};
      automatic int fd[3:0] = '{4, 3, 2, 1};
      automatic int f2[2][4] = '{'{1, 2, 3, 4}, '{5, 6, 7, 8}};
      automatic int qs[$] = '{1, 2, 3, 4};
      automatic int ds[] = '{1, 2, 3, 4};
      automatic bit [99:0] ws[4] = '{100'd1, 100'd2, 100'd3, 100'd4};
      int ri;
      int rq[$];
      automatic ArrayMethodDerived obj = new;
      automatic ArrayMethodParam #(4) pobj = new;  // Sets the static array
      `checkh(fs[1:2].sum(), 5);
      `checkh(fs[1:2].sum() with (item * 10), 50);
      `checkh(fs[1+:2].product(), 6);
      `checkh(fs[3-:2].xor(), 3 ^ 4);
      `checkh(fs[0:2].and(), 1 & 2 & 3);
      `checkh(fs[0:2].or(), 1 | 2 | 3);
      `checkh(fd[2:1].sum(), 5);
      `checkh(f2[1][1:2].sum(), 13);
      `checkh(ws[1:2].sum(), 100'd5);
      rq = fs[0:2].max();
      `checkp(rq, "'{'h3}");
      rq = fs[1:3].find(x) with (x > 2);
      `checkp(rq, "'{'h3, 'h4}");
      `checkh(qs[1:2].sum(), 5);
      `checkh(qs[1:2].sum() with (item * 10), 50);
      `checkh(qs[1:$].sum(), 9);
      `checkh(qs[1:2].size(), 2);
      // A queue slice is a queue, indexed from 0 (IEEE 1800-2023 7.10.1)
      ri = qs[1:2].sum(x) with (x.index);
      `checkh(ri, 1);
      rq = qs[1:3].find_first_index(x) with (x == 3);
      `checkp(rq, "'{'h1}");
      rq = qs[1:3].map(x) with (x * 2);
      `checkp(rq, "'{'h4, 'h6, 'h8}");
      rq = qs[0:2].min();
      `checkp(rq, "'{'h1}");
      `checkh(ds[1:2].sum(), 5);
      `checkh(ds[1:2].sum() with (item * 10), 50);
      rq = ds[0:3].unique();
      `checkp(rq, "'{'h1, 'h2, 'h3, 'h4}");
      `checkh(array_method_pkg::pq[1:2].sum(), 5);
      `checkh(obj.via_super(), 5);
      `checkh(obj.via_this(), 7);
      `checkh(obj.own(), 3);
      `checkh(obj.bq[1:2].sum(), 5);
      `checkh(obj.w[1:2].sum(), 100'd5);
      `checkh(ArrayMethodDerived::sq[0:1].sum(), 3);
      `checkh(ArrayMethodParam#(4)::sq[1:2].sum(), 5);
      `checkh(u_sub.hq[1:2].sum(), 5);
      `checkh(u_ifc.iq[1:2].sum(), 5);
      `checkh(u_ifcs[1].iq[2:3].sum(), 7);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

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

module t;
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

    begin
      int qm[$], qr[$], m[int];
      int um[1:3], d[3:1], n[-2:1], ng[0:-1];
      bit [6:0] up[3:5], dn[5:3];
      longint s;
      qm = '{7, 20, 9};
      um = '{7, 20, 9};
      d = '{7, 8, 9};
      n = '{4, 5, 6, 7};
      ng = '{5, 6};
      m[0] = 1;
      up = '{1, 2, 3};
      dn = '{1, 2, 3};
      qr = qm.max() with ((item.index - 1) < 0 ? 0 : item);
      `checkp(qr, "'{'h14}");
      qr = um.min() with (item.index == 2 ? 0 : item);
      `checkp(qr, "'{'h14}");
      qr = um.unique() with (item.index < 3);
      `checkp(qr, "'{'h7, 'h9}");
      qr = um.unique();
      `checkp(qr, "'{'h7, 'h14, 'h9}");
      qr = um.min() with (real'(item));
      `checkp(qr, "'{'h7}");
      qr = um.find_index with (item.index == 3);
      `checkp(qr, "'{'h3}");
      qr = um.map with (item.index);
      `checkp(qr, "'{'h1, 'h2, 'h3}");
      i = d.xor with (item * item.index);
      `checkh(i, 32'hc);
      i = n.sum with (item * item.index);
      `checkh(i, -32'sd6);
      i = q.sum(x) with (q.sum with (x.index));
      `checkh(i, 32'd50);
      i = d.sum(e) with (qm.sum() with (item + e.index));
      `checkh(i, 32'd126);
      i = up.sum(u) with (dn.sum(d) with (u.index * d.index));
      `checkh(i, 32'd144);
      i = ng.sum(x) with (q.sum() with (x.index % 7));
      `checkh(i, -32'sd5);
      s = ng.sum(x) with (q.sum() with (longint'(x) * x.index));
      `checkh(s, -64'sd30);
      i = qm.sum(x) with (m.sum() with ((x.index - 1) < 0 ? 1 : 0));
      `checkh(i, 32'd1);
    end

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

    // Test: 'with' keys of another type than the items
    begin
      byte f[3:1];
      string s[2:0];
      byte r[$];
      string rs[$];
      int ri[$];
      f = '{1, 2, 3};
      r = f.unique(x) with (int'(x) * 256);
      `checkh(r.size(), 3);
      ri = f.unique_index(x) with (int'(x) * 256);
      `checkh(ri.size(), 3);
      s = '{"aa", "b", "cc"};
      rs = s.unique(x) with (x.len());
      `checkh(rs.size(), 2);
      ri = s.unique_index(x) with (x.len());
      `checkh(ri.size(), 2);
    end
    // Indexed part-select based on the 'with' item
    begin
      bit [2:0] q[$];
      bit [14:0] p;
      // verilator lint_off ASCRANGE
      bit [1:15] pa;
      // verilator lint_on ASCRANGE
      int r[$];
      q = '{3, 1, 6, 0};
      p = 15'h1b39;
      pa = 15'h1b39;
      i = q.sum() with (int'(p[item * 2 +: 3]));
      `checkh(i, 32'd12);
      i = q.sum() with (int'(p[item * 2 + 2 -: 3]));
      `checkh(i, 32'd12);
      i = q.sum() with (int'(p[item.index * 3 +: 3]));
      `checkh(i, 32'd17);
      i = q.sum() with (int'(pa[item + 1 +: 3]));
      `checkh(i, 32'd13);
      r = q.find_index() with (p[item * 2 +: 2] == 2'd2);
      `checkp(r, "'{'h1}");
    end
    begin
      bit [2:0] d[];
      bit [2:0] f[4];
      bit [2:0] a[int];
      bit [14:0] p;
      d = '{3, 1, 6, 0};
      f = '{3, 1, 6, 0};
      a = '{-2: 3, 5: 1, 9: 6};
      p = 15'h1b39;
      i = d.sum() with (int'(p[item * 2 +: 3]));
      `checkh(i, 32'd12);
      i = f.sum() with (int'(p[item * 2 +: 3]));
      `checkh(i, 32'd12);
      i = a.sum() with (int'(p[item * 2 +: 3]));
      `checkh(i, 32'd11);
      i = f.sum() with (d.sum() with (int'(p[item.index * 2 +: 2])));
      `checkh(i, 32'd24);
      i = d.sum(x) with (f.sum(y) with (int'(p[x.index * 3 +: 2])));
      `checkh(i, 32'd20);
      i = d.sum(item) with (f.sum(x) with (int'(p[item.index * 2 +: 2])));
      `checkh(i, 32'd24);
      i = d.sum() with (int'(p[f.sum() with (item.index * 0) + 3 +: 2]));
      `checkh(i, 32'd12);
      i = int'(p[f.sum() with (item.index * 0) + 3 -: 2]);
      `checkh(i, 32'd2);
      i = f.sum() with (int'(p[d.sum(y) with (item.index * 0) + 3 +: 2]));
      `checkh(i, 32'd12);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

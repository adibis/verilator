// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2020 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

module sub #(
    parameter int W = 1
);
  bit [W-1:0] d[];
  logic [W-1:0] q[$];

  initial begin
    `checkd($bits(d), 0);
    `checkd($bits(q), 0);
    for (int n = 1; n <= 5; ++n) begin
      d = new[n](d);
      q.push_back('1);
      `checkd($bits(d), n * W);
      `checkd($bits(q), n * W);
    end
    d.delete();
    void'(q.pop_front());
    `checkd($bits(d), 0);
    `checkd($bits(q), 4 * W);
  end
endmodule

module t;
  typedef struct packed {
    logic [2:0] a;
    bit [9:0] b;
  } ps_t;
  typedef struct {
    int i;
    byte b;
    real r;
  } us_t;
  typedef enum logic [4:0] {
    E0,
    E1
  } e_t;
  typedef bit [3:1] elem_t;

  typedef int da_t[];
  typedef da_t da2_t;
  typedef bit [4:0] q5_t[$];

  class Cls;
    bit [12:0] m[$];
    da2_t td;
  endclass

  function automatic q5_t make_q(int n);
    q5_t r;
    repeat (n) r.push_back(5'h3);
    return r;
  endfunction

  for (genvar w = 1; w <= 65; ++w) begin : g_w
    sub #(.W(w)) u_sub ();
  end

  initial begin
    integer a[];
    `checkd($bits(a), 0);
    a = new[10];
    `checkd($bits(a), 10 * 32);
    a = new[1];
    `checkd($bits(a), 32);
  end

  initial begin
    bit [6:0] q[$];
    `checkd($bits(q), 0);
    q.push_back(7'h1);
    `checkd($bits(q), 7);
    q.push_back(7'h2);
    q.push_back(7'h3);
    `checkd($bits(q), 3 * 7);
    `checkd($bits(q) + 1, 22);
    `checkd($bits(q[1:2]), 14);
    `checkd($bits(q[0]), 7);
    `checkd($bits(q) == $size(q) * 7, 1'b1);
    q = {};
    `checkd($bits(q), 0);
  end

  initial begin
    ps_t ps[];
    us_t us[$];
    e_t en[];
    real rq[$];
    elem_t el[];
    // verilator lint_off ASCRANGE
    bit [0:2] asc[$];
    // verilator lint_on ASCRANGE
    logic [3:0] nest[][2][1:3];
    ps = new[2];
    `checkd($bits(ps), 2 * 13);
    us.push_back('{1, 2, 3.0});
    `checkd($bits(us), 32 + 8 + 64);
    en = new[4];
    `checkd($bits(en), 4 * 5);
    rq.push_back(1.0);
    `checkd($bits(rq), 64);
    el = new[3];
    `checkd($bits(el), 3 * 3);
    asc.push_back(3'b101);
    `checkd($bits(asc), 3);
    nest = new[5];
    `checkd($bits(nest), 5 * 2 * 3 * 4);
    `checkd($bits(nest) * $bits(el), 120 * 9);
  end

  initial begin
    Cls c;
    c = new;
    c.m.push_back(1);
    c.m.push_back(2);
    `checkd($bits(c.m), 26);
    c.td = new[3];
    `checkd($bits(c.td), 96);
  end

  initial begin
    typedef struct {
      bit [6:0] q[$];
      q5_t tq;
    } s_t;
    da_t d1;
    da2_t d2;
    q5_t q1;
    s_t s;
    s_t sa[2];
    `checkd($bits(d1), 0);
    d1 = new[3];
    d2 = new[2];
    q1.push_back(1);
    `checkd($bits(d1), 96);
    `checkd($bits(d2), 64);
    `checkd($bits(q1), 5);
    s.q = '{1, 2};
    s.tq.push_back(1);
    sa[1].q.push_back(1);
    `checkd($bits(s.q), 14);
    `checkd($bits(s.tq), 5);
    `checkd($bits(sa[1].q), 7);
    `checkd($bits(sa[0].q), 0);
    `checkd($bits(make_q(4)), 20);
  end

  initial begin
    typedef struct {int q[$];} in_t;
    typedef struct {
      in_t in;
      in_t ia[2];
    } out_t;
    out_t s;
    out_t sa[3];
    s.in.q = '{1, 2, 3};
    s.ia[1].q.push_back(1);
    sa[2].in.q.push_back(4);
    `checkd($bits(s.in.q), 96);
    `checkd($bits(s.ia[1].q), 32);
    `checkd($bits(sa[2].in.q), 32);
    `checkd($bits(sa[1].in.q), 0);
  end

  initial begin
    #1;
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define checkq(a, b) \
  `checkd($size(a), $size(b)) `checkd($high(a), $high(b)) `checkd($low(a), $low(b)) \
  `checkd($left(a), $left(b)) `checkd($right(a), $right(b)) \
  `checkd($increment(a), $increment(b)) `checkd($dimensions(a), $dimensions(b)) \
  `checkd($unpacked_dimensions(a), $unpacked_dimensions(b))
// verilog_format: on

package pkg;
  typedef bit [6:0] q7_t[$];
endpackage

module t;
  typedef int da_t[];
  typedef da_t da2_t;
  typedef byte q_t[$];
  typedef bit [4:0] qb_t[$:9];
  typedef pkg::q7_t pq_t;
  typedef int aa_t[int];
  typedef aa_t aa2_t;
  typedef bit [2:0] row_t[];

  class Cls;
    da2_t m;
  endclass

  function automatic q_t make_q(int n);
    q_t r;
    repeat (n) r.push_back(8'h5);
    return r;
  endfunction

  initial begin
    int d0[];
    da_t d1;
    da2_t d2;
    for (int n = 0; n <= 3; ++n) begin
      d0 = new[n];
      d1 = new[n];
      d2 = new[n];
      `checkd($size(d1), n);
      `checkd($high(d2), n - 1);
      `checkd($right(d1), n - 1);
      `checkq(d1, d0)
      `checkq(d2, d0)
    end
  end

  initial begin
    byte q0[$];
    q_t q1;
    qb_t q2;
    pq_t q3;
    q0 = '{1, 2};
    q1 = '{1, 2};
    q2 = '{1, 2};
    q3 = '{1, 2};
    `checkd($size(q1), 2);
    `checkd($high(q2), 1);
    `checkd($size(q3), 2);
    `checkd($increment(q1), -1);
    `checkq(q1, q0)
    `checkq(q2, q0)
    `checkq(q3, q0)
    q1.delete();
    q0.delete();
    `checkd($size(q1), 0);
    `checkq(q1, q0)
  end

  initial begin
    int a0[int];
    aa_t a1;
    aa2_t a2;
    a0[5] = 1;
    a0[-2] = 2;
    a1[5] = 1;
    a1[-2] = 2;
    a2[5] = 1;
    a2[-2] = 2;
    `checkq(a1, a0)
    `checkq(a2, a0)
  end

  initial begin
    bit [2:0] m0[$][];
    row_t m1[$];
    row_t r;
    r = new[4];
    m0.push_back(r);
    m1.push_back(r);
    `checkd($size(m1), 1);
    `checkd($size(m1[0]), 4);
    `checkq(m1, m0)
    `checkq(m1[0], m0[0])
  end

  initial begin
    typedef struct {
      bit [6:0] q[$];
      da_t d;
    } s_t;
    s_t s;
    s_t sa[2];
    s.q.push_back(1);
    s.d = new[3];
    sa[1].q = '{1, 2, 3};
    `checkd($size(s.q), 1);
    `checkd($high(s.d), 2);
    `checkd($size(sa[1].q), 3);
    `checkd($size(sa[0].q), 0);
    `checkd($high(sa[0].q), -1);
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
    `checkd($size(s.in.q), 3);
    `checkd($right(s.in.q), 2);
    `checkd($high(s.ia[1].q), 0);
    `checkd($size(sa[2].in.q), 1);
    `checkd($size(sa[1].in.q), 0);
  end

  initial begin
    Cls c;
    c = new;
    c.m = new[6];
    `checkd($size(c.m), 6);
    `checkd($high(c.m), 5);
    `checkd($size(make_q(4)), 4);
    `checkd($high(make_q(2)), 1);
  end

  initial begin
    #1;
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

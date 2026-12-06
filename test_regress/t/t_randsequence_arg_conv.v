// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define checkr(gotv,expv) do if ((gotv) != (expv)) begin $write("%%Error: %s:%0d:  got=%f exp=%f\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define checks(gotv,expv) do if ((gotv) != (expv)) begin $write("%%Error: %s:%0d:  got='%s' exp='%s'\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

module t;
  typedef enum bit [6:0] {
    A = 2,
    B = 4
  } e_t;

  class Cls;
    int x;
  endclass

  typedef struct {
    int a;
    int b;
  } pair_t;

  typedef int int_q_t[$];

  // verilog_format: off
  initial begin
    // Width and sign follow the formal
    int got_q[$];
    for (int n = -3; n < 3; ++n) begin
      automatic byte signed sb = 8'(n);
      automatic bit signed [6:0] s7 = 7'(n);
      automatic int i = n + 20;
      got_q = {};
      // verilator lint_off WIDTH
      randsequence(main)
        main : wide(sb) wide(s7) narrow(i) narrow(37) fill('1) fill;
        void wide(int v) : { got_q.push_back(v); };
        void narrow(bit [3:0] v) : { got_q.push_back(int'(v)); };
        void fill(bit [14:0] v = '1) : { got_q.push_back(int'(v)); };
      endsequence
      // verilator lint_on WIDTH
      `checkd(got_q == int_q_t'{n, n, (n + 20) % 16, 5, 'h7fff, 'h7fff}, 1'b1);
    end
  end

  initial begin
    automatic real r = 2.75;
    automatic int i = 3;
    automatic string s = "ab";
    automatic e_t e = B;
    automatic Cls c = new;
    real rgot;
    int igot;
    string sgot, rsgot, resgot, rsexp, resexp;
    e_t egot;
    Cls cgot;
    // verilator lint_off REALCVT
    randsequence(main)
      main : to_int(r) to_real(i) to_str(s) to_enum(e) to_cls(c) r_str(r) re_str(r + 62.25);
      void r_str(string v) : { rsgot = v; };
      void re_str(string v) : { resgot = v; };
      void to_int(int v) : { igot = v; };
      void to_real(real v) : { rgot = v; };
      void to_str(string v) : { sgot = v; };
      void to_enum(e_t v) : { egot = v; };
      void to_cls(Cls v) : { cgot = v; };
    endsequence
    `checkd(igot, 3);
    `checkr(rgot, 3.0);
    `checks(sgot, "ab");
    `checkd(egot, B);
    `checkd(cgot == c, 1'b1);
    // A real to a string formal is rounded and converted like an integral value
    rsexp = r;
    resexp = r + 62.25;
    `checks(rsgot, rsexp);
    `checks(resgot, resexp);
    randsequence(main)
      main : to_int(1.5) to_real(2) to_str("cd") to_enum(A) to_cls(null);
      void to_int(int v) : { igot = v; };
      void to_real(real v) : { rgot = v; };
      void to_str(string v) : { sgot = v; };
      void to_enum(e_t v) : { egot = v; };
      void to_cls(Cls v) : { cgot = v; };
    endsequence
    // verilator lint_on REALCVT
    `checkd(igot, 2);
    `checkr(rgot, 2.0);
    `checks(sgot, "cd");
    `checkd(egot, A);
    `checkd(cgot == null, 1'b1);
    randsequence(main)
      main : to_str(16'h4142) to_bits(e.next());
      void to_str(string v) : { sgot = v; };
      void to_bits(bit [6:0] v) : { igot = int'(v); };
    endsequence
    `checks(sgot, "AB");
    `checkd(igot, 2);
    egot = A;
    randsequence(main)
      main : step;
      void step : { egot = egot.next(); };
    endsequence
    `checkd(egot, B);
  end

  initial begin
    // An expression takes the formal's width, keeping the carry
    automatic bit [6:0] a = 127;
    automatic bit [6:0] b = 1;
    int got;
    // verilator lint_off WIDTH
    randsequence(main)
      main : sum(a + b);
      void sum(bit [14:0] v) : { got = int'(v); };
    endsequence
    // verilator lint_on WIDTH
    `checkd(got, 128);
  end

  initial begin
    // Unpacked values copy to equivalent formals element by element from the left
    automatic int rev[2:0] = '{1, 2, 3};
    automatic pair_t pr = '{a: 4, b: 5};
    int got;
    randsequence(main)
      main : arr(rev) st(pr);
      void arr(int v[3]) : { got = v[0] * 100 + v[1] * 10 + v[2]; };
      void st(pair_t p) : { got = got * 100 + p.a * 10 + p.b; };
    endsequence
    `checkd(got, 12345);
  end

  initial begin
    // Arrays with equivalent elements copy to array formals of any kind, of the same size if fixed
    automatic int fa[3] = '{1, 2, 3};
    automatic int da[] = '{4, 5};
    automatic int qa[$] = '{6};
    automatic int aa[int] = '{3: 7};
    int got_q[$];
    randsequence(main)
      main : dyn(fa) que(da) dyn(qa) assoc(aa) empty('{}) fix2(da) fix1(qa);
      void dyn(int v[]) : { got_q.push_back(v.size() * 10 + v[0]); };
      void que(int v[$]) : { got_q.push_back(v.size() * 10 + v[0]); };
      void assoc(int v[int]) : { got_q.push_back(v.num() * 10 + v[3]); };
      void empty(int v[$]) : { got_q.push_back(v.size()); };
      void fix2(int v[2]) : { got_q.push_back(v[0] * 10 + v[1]); };
      void fix1(int v[1]) : { got_q.push_back(v[0]); };
    endsequence
    `checkd(got_q == int_q_t'{31, 24, 16, 17, 0, 45, 6}, 1'b1);
  end

  initial begin
    // A ref formal refers to its actual of an equivalent type, also a member; output and inout
    // formals assign back converted
    automatic int cnt = 3;
    automatic byte unsigned ub = 7;
    automatic pair_t pm = '{a: 1, b: 2};
    automatic Cls co = new;
    automatic int arr[2] = '{1, 2};
    automatic byte signed sb = 0;
    automatic bit [7:0] ua[2] = '{1, 2};
    automatic real rr = 1.5;
    int i1, i2, i3;
    // verilator lint_off WIDTH
    // verilator lint_off REALCVT
    randsequence(main)
      main : incr(cnt) incr(cnt) incr8(ub) incr32(pm.a) incr32(co.x)
             out_b(i1) out_i(sb) io_b(arr[1]) out_r(i2) cref(cnt) incr_ua(ua) as_str(rr);
      void incr(ref int v) : { v = v + 1; };
      void incr8(ref bit [7:0] v) : { v = v + 1; };
      void incr32(ref bit signed [31:0] v) : { v = v + 1; };
      void out_b(output byte signed v) : { v = -3; };
      void out_i(output int v) : { v = 300; };
      void io_b(inout byte v) : { v = v + 8'd254; };
      void out_r(output real v) : { v = 2.6; };
      void cref(const ref int v) : { i3 = v; };
      void incr_ua(ref byte unsigned v[2]) : { v[1] = v[1] + 1; };
      void as_str(string v) : { };
    endsequence
    // verilator lint_on REALCVT
    // verilator lint_on WIDTH
    `checkd(cnt, 5);
    `checkd(ub, 8);
    `checkd(pm.a, 2);
    `checkd(co.x, 1);
    `checkd(i1, -3);
    `checkd(sb, 44);
    `checkd(arr[1], 0);
    `checkd(i2, 3);
    `checkd(i3, 5);
    `checkd(ua[1], 3);
  end

  initial begin
    // Named and skipped arguments
    automatic byte signed sb = -1;
    automatic int i = 5;
    int got_q[$];
    // verilator lint_off WIDTH
    randsequence(main)
      main : named(.b(sb), .a(i)) skipped(, sb);
      void named(int a, int b) : { got_q.push_back(a); got_q.push_back(b); };
      void skipped(int a = 7, int b = 0) : { got_q.push_back(a); got_q.push_back(b); };
    endsequence
    // verilator lint_on WIDTH
    `checkd(got_q == int_q_t'{5, -1, 7, -1}, 1'b1);

    $write("*-* All Finished *-*\n");
    $finish;
  end
  // verilog_format: on
endmodule

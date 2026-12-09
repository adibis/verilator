// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define checkh(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got='h%x exp='h%x\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define checks(gotv,expv) do if ((gotv) != (expv)) begin $write("%%Error: %s:%0d:  got='%s' exp='%s'\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

typedef struct packed {
  bit [3:0] a;
  bit [3:0] b;
} ps_t;
typedef struct {
  int i;
  string s;
} us_t;

class Cls;
  int k;
  int arr[4];
  function new(int v);
    k = v;
  endfunction
endclass

module t;
  function automatic bit [7:0] peek(const ref bit [7:0] e);
    return e;
  endfunction
  function automatic void bump(ref int v);
    ++v;
  endfunction
  function automatic int add2(int a, int b);
    return a + b;
  endfunction
  int cnt = 1;
  function automatic int nextIdx();
    return cnt++;
  endfunction

  // A read at a variable index out of range gives the element type's default, and a write
  // there does nothing (IEEE 1800-2023 7.4.6)
  initial begin
    int t[3];
    bit [3:0] tbl[6:2];
    logic [31:0] l[4];
    int i;
    t = '{1, 2, 3};
    tbl = '{4'd5, 4'd4, 4'd3, 4'd2, 4'd1};
    l = '{32'h1234_5678, 32'h9abc_def0, 32'h0f0f_0f0f, 32'h1111_1111};
    i = int'($time) + 4;
    `checkd(t[i], 0);
    `checkd(tbl[i + 6], 0);
    `checkd(tbl[i - 7], 0);
    // An x, which Verilator gives as 0 or a random value, not an element
    if (l[i] === l[0]) `stop;
    t[i] = 9;
    `checkd(t[0] + t[1] + t[2], 6);
    // An assignment's value is the value assigned, also when the write is dropped
    // verilator lint_off ASSIGNEQEXPR
    `checkd((t[i] = 5), 5);
    // verilator lint_on ASSIGNEQEXPR
    `checkd((t[i] += 2), 2);
    `checkd(t[0] + t[1] + t[2], 6);
  end

  // A narrow signed index keeps its sign when the low index is rebased away
  initial begin
    bit [7:0] n[-2:1];
    bit [7:0] w[2:5];
    bit signed [6:0] si;
    logic signed [64:0] wi;
    n = '{8'h11, 8'h22, 8'h33, 8'h44};
    w = '{8'h55, 8'h66, 8'h77, 8'h88};
    si = 7'(int'($time)) - 7'sd2;
    `checkh(n[si], 8'h11);
    `checkh(peek(n[si]), 8'h11);
    si = si - 7'sd1;
    `checkh(n[si], 8'h00);
    si = -7'sd60;
    `checkh(w[si], 8'h00);

    wi = 65'(int'($time)) + 65'h1_0000_0000_0000_0002;
    // verilator lint_off WIDTHTRUNC
    `checkh(w[wi], 8'h00);
    wi = 65'(int'($time)) + 65'sd3;
    `checkh(w[wi], 8'h66);
    // verilator lint_on WIDTHTRUNC
  end

  // The index expression is self-determined (IEEE 1800-2023 11.6.1) before its range check
  initial begin
    bit [7:0] a5[5:270];
    bit [7:0] a4[-4:200];
    byte r;
    foreach (a5[k]) a5[k] = 8'(k);
    foreach (a4[k]) a4[k] = 8'(k + 10);
    r = -8'sd4 + 8'(int'($time));
    `checkh(a5[r >> 1], 8'd126);
    `checkh(a5[r >>> 1], 8'h00);
    `checkh(a4[r >>> 1], 8'd8);
    `checkh(a4[r + 8'sd1], 8'd7);
  end

  // Struct, class handle and array elements read the default of what is read, also for an index
  // of the array's index width
  initial begin
    ps_t p[3];
    ps_t p14[1:4];
    us_t us[3];
    Cls ch[3];
    int m[3][2];
    int i;
    bit [1:0] i2;
    byte unsigned ix;
    p = '{8'h12, 8'h34, 8'h56};
    p14 = '{8'h22, 8'h23, 8'h24, 8'h25};
    us[0] = '{1, "x"};
    us[1] = '{2, "y"};
    us[2] = '{3, "z"};
    foreach (ch[j]) ch[j] = new(j + 10);
    m = '{'{1, 2}, '{3, 4}, '{5, 6}};
    i = int'($time) + 3;
    i2 = 2'(i);
    ix = 8'(i + 1);
    // verilator lint_off WIDTHTRUNC
    `checkh(p[i], 8'h00);
    `checkh(p14[ix + 8'd1], 8'h00);
    `checkd(us[i2].i, 0);
    `checkd(us[ix].i, 0);
    `checks(us[i].s, "");
    `checkd(ch[i] == null, 1);
    `checkd(ch[nextIdx()].k, 11);
    `checkd(m[ix][1], 0);
    `checkd(add2(us[0].i, us[ix].i), 1);
    p[i] = 8'hff;
    p14[ix + 8'd1] = 8'hff;
    us[i] = '{9, "w"};
    us[ix].i = 8;
    ch[i] = null;
    m[ix][1] = 99;
    // verilator lint_on WIDTHTRUNC
    `checkh(p[0], 8'h12);
    `checkh(p14[1], 8'h22);
    `checkd(us[0].i, 1);
    `checkd(ch[0] == null, 0);
    `checkd(m[0][1], 2);
    bump(us[i-2].i);
    `checkd(us[1].i, 3);
  end

  // A foreach loop variable indexes its own array in range
  initial begin
    int a[4];
    int n[-2:1];
    int m2[2][4];
    Cls h;
    int sum;
    h = new(0);
    foreach (a[j]) a[j] = j + 1;
    foreach (n[j]) n[j] = j;
    foreach (m2[j, k]) m2[j][k] = j + k;
    foreach (h.arr[j]) h.arr[j] = j;
    sum = 0;
    foreach (a[j]) sum += a[j];
    foreach (n[j]) sum += n[j];
    foreach (m2[j, k]) sum += m2[j][k];
    foreach (h.arr[j]) sum += h.arr[j];
    `checkd(sum, 30);
    // A loop variable written in the body can leave the range
    foreach (a[j]) begin
      if (j == 1) j = 6;
      sum += a[j];
    end
    `checkd(sum, 31);
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

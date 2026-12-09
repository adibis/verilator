// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkh(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got='h%x exp='h%x\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// Enum next() and prev() with a step known only at run time (IEEE 1800-2023 6.19.5.3, 6.19.5.4)
module t;
  // Sparse, and not in value order
  typedef enum logic [3:0] {
    E4A = 4'd9,
    E4B = 4'd2,
    E4C = 4'd14,
    E4D = 4'd5
  } e4_t;
  typedef e4_t e4_alias_t;
  typedef int unsigned step_t;
  // Values too far apart for a table indexed by value
  typedef enum int {
    SA = -100000,
    SB = 7,
    SC = 'h7fff_fff0,
    SD = -1,
    SE = 0
  } s_t;
  typedef enum bit [71:0] {
    WA = 72'h1,
    WB = 72'hff_0000_0000_0000_0002,
    WC = 72'h80_0000_0000_0000_0000
  } w_t;
  typedef enum logic [3:0] {ONLY = 4'd6} one_t;
  typedef enum logic [3:0] {
    X0 = 4'hf,
    X1 = 4'h7,
    X2 = 4'hb,
    X3 = 4'hd,
    X4 = 4'ha,
    X5 = 4'h4,
    X6 = 4'h1,
    X7 = 4'hc,
    X8 = 4'h9,
    X9 = 4'h2,
    X10 = 4'h5
  } x_t;

  function automatic e4_t nx(e4_t v, int unsigned k);
    return v.next(k);
  endfunction
  localparam e4_t P = nx(E4B, 6);

  class Holder;
    bit [2:0] k = 3'd3;
  endclass
  typedef struct {bit [2:0] f;} st_t;

  int calls = 0;
  function automatic e4_t value_of(e4_t v);
    ++calls;
    return v;
  endfunction

  initial begin
    begin
      automatic e4_t seq[4] = '{E4A, E4B, E4C, E4D};
      e4_alias_t e;
      for (int i = 0; i < 4; ++i) begin
        for (step_t n = 0; n < 10; ++n) begin
          e = seq[i];
          `checkh(e.next(n), seq[(i + n) % 4]);
          `checkh(e.prev(n), seq[(i + 4 - n % 4) % 4]);
          `checkh(e.next(n).prev(n), e);
        end
      end
      // Not an item
      e = e4_t'(4'd3);
      for (step_t n = 0; n < 3; ++n) begin
        `checkh(e.next(n), 4'd0);
        `checkh(e.prev(n), 4'd0);
      end
      `checkh(P, E4D);
    end
    // The step converts as a constant step does
    begin
      automatic x_t e = X3;
      automatic int k = -1;
      automatic longint q = 64'h1_0000_0003;
      automatic real r = 2.6;
      automatic e4_t s = E4C;
      automatic bit [2:0] steps[2] = '{3'd1, 3'd6};
      automatic bit [7:0] v = 8'h52;
      automatic Holder h = new;
      automatic st_t st = '{f: 3'd5};
      `checkh(e.next(steps[1]), e.next(6));
      `checkh(e.next(v[2:0]), e.next(2));
      `checkh(e.next(h.k), e.next(3));
      `checkh(e.prev(st.f), e.prev(5));
      `checkh(e.next(k), e.next(-1));
      `checkh(e.next(k), e.next('1));
      // verilator lint_off WIDTHTRUNC
      `checkh(e.next(q), e.next(64'h1_0000_0003));
      // verilator lint_on WIDTHTRUNC
      // verilator lint_off REALCVT
      `checkh(e.next(r), e.next(3));
      // verilator lint_on REALCVT
      `checkh(e.prev(s), e.prev(E4C));
    end
    // Each of the value and the step is evaluated once
    begin
      automatic step_t n = 1;
      `checkh(value_of(E4C).next(n++), E4D);
      `checkd(n, 2);
      `checkd(calls, 1);
    end
    begin
      automatic s_t seq[5] = '{SA, SB, SC, SD, SE};
      s_t s;
      for (int i = 0; i < 5; ++i) begin
        for (step_t n = 0; n < 12; ++n) begin
          s = seq[i];
          `checkh(s.next(n), seq[(i + n) % 5]);
          `checkh(s.prev(n), seq[(i + 5 - n % 5) % 5]);
        end
      end
      s = s_t'(5);
      for (step_t n = 0; n < 3; ++n) `checkh(s.next(n), 0);
    end
    begin
      automatic w_t seq[3] = '{WA, WB, WC};
      w_t w;
      for (int i = 0; i < 3; ++i) begin
        for (step_t n = 0; n < 7; ++n) begin
          w = seq[i];
          `checkh(w.next(n), seq[(i + n) % 3]);
          `checkh(w.prev(n), seq[(i + 3 - n % 3) % 3]);
        end
      end
      w = w_t'(72'h5);
      for (step_t n = 0; n < 3; ++n) `checkh(w.prev(n), 72'h0);
    end
    begin
      automatic one_t o = ONLY;
      for (step_t n = 0; n < 3; ++n) begin
        `checkh(o.next(n), ONLY);
        `checkh(o.prev(n), ONLY);
        `checkh(one_t'(4'd2).next(n), 4'd0);
        `checkh(one_t'(4'd14).prev(n), 4'd0);
      end
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2022 Antmicro Ltd
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv, expv) do if ((gotv) !== (expv)) begin \
  $write("%%Error: %s:%0d: got=%0d exp=%0d (%s !== %s)\n", \
         `__FILE__, `__LINE__, (gotv), (expv), `"gotv`", `"expv`"); \
  `stop; \
end while (0)
// verilog_format: on

module t (
    input clk
);

  global clocking @(posedge clk);
  endclocking

  int cyc = 0;
  logic [4:0] val = 0;

  always @(posedge clk) begin
    cyc <= cyc + 1;
    val = ~val;
  end

  property check(cyc_mod_2, untyped expected);
    @(posedge clk) cyc % 2 == cyc_mod_2 |=> val == expected;
  endproperty

  property sampled_values(signal);
    @(posedge clk) ($changed(signal) == $changed(cyc))
    && ($changed_gclk(signal) == $changed_gclk(cyc))
    && ($changing_gclk(signal) == $changing_gclk(cyc))
    && ($falling_gclk(signal) == $falling_gclk(cyc))
    && ($fell(signal) == $fell(cyc))
    && ($fell_gclk(signal) == $fell_gclk(cyc))
    && ($future_gclk(signal) == $future_gclk(cyc))
    && ($past(signal) == $past(cyc))
    && ($past_gclk(signal) == $past_gclk(cyc))
    && ($rising_gclk(signal) == $rising_gclk(cyc))
    && ($rose(signal) == $rose(cyc))
    && ($rose_gclk(signal) == $rose_gclk(cyc))
    && ($sampled(signal) == $sampled(cyc))
    && ($stable(signal) == $stable(cyc))
    && ($stable_gclk(signal) == $stable_gclk(cyc))
    && ($steady_gclk(signal) == $steady_gclk(cyc));
  endproperty

  // Index formals remain untyped until property argument substitution.
  int queue_values[$] = '{0, 1, 2, 3};
  int dynamic_values[] = '{4, 5, 6, 7};

  property queue_index(idx, expected);
    @(posedge clk) queue_values[idx] == expected;
  endproperty

  property dynamic_index(idx, expected);
    @(posedge clk) dynamic_values[idx] == expected;
  endproperty

  assert property (queue_index(cyc % 4, cyc % 4))
  else $stop;

  assert property (dynamic_index(cyc % 4, 4 + cyc % 4))
  else $stop;

  assert property (sampled_values(cyc));

  assert property (check(0, 5'b11111))
  else begin
    // Assertion should pass
    $display("[%0t] Assert failed, but shouldn't", $time);
    $stop;
  end

  // Concatenation of an untyped port takes the width of each instance's actual argument
  int concat_passes[8];
  int inline_passes[8];
  logic [1:0] rows[2];
  assign rows[0] = cyc[1:0];
  assign rows[1] = cyc[2:1];

  property concat_ones(v);
    @(posedge clk) {v} == '1;
  endproperty

  property concat_pair(v);
    @(posedge clk) {v, v} == 6'b101101;
  endproperty

  property concat_twice(v);
    @(posedge clk) {2{v}} == 4'b1111;
  endproperty

  property concat_chain(w);
    concat_ones(2'(w));
  endproperty

  property concat_typed(bit [1:0] t);
    concat_ones(t);
  endproperty

  property concat_forward(w);
    concat_typed(2'(w));
  endproperty

  property concat_mixed(v, bit [1:0] t);
    @(posedge clk) {v} == t;
  endproperty

  property concat_row(v[2]);
    @(posedge clk) {v[1]} == '1;
  endproperty

  property concat_unused(v);
    @(posedge clk) {v} == '1;
  endproperty

  assert property (concat_ones(cyc[2:0])) concat_passes[0]++;
  assert property (@(posedge clk) {cyc[2:0]} == '1) inline_passes[0]++;
  assert property (concat_ones(val)) concat_passes[1]++;
  assert property (@(posedge clk) {val} == '1) inline_passes[1]++;
  assert property (concat_pair(cyc[2:0])) concat_passes[2]++;
  assert property (@(posedge clk) {cyc[2:0], cyc[2:0]} == 6'b101101) inline_passes[2]++;
  assert property (concat_twice(cyc[1:0])) concat_passes[3]++;
  assert property (@(posedge clk) {2{cyc[1:0]}} == 4'b1111) inline_passes[3]++;
  assert property (concat_chain(cyc[2:0])) concat_passes[4]++;
  assert property (@(posedge clk) {2'(cyc[2:0])} == '1) inline_passes[4]++;
  assert property (concat_forward(cyc[2:0])) concat_passes[5]++;
  assert property (@(posedge clk) {2'(cyc[2:0])} == '1) inline_passes[5]++;
  assert property (concat_row(rows)) concat_passes[6]++;
  assert property (@(posedge clk) {rows[1]} == '1) inline_passes[6]++;
  assert property (concat_mixed(cyc[1:0], cyc[2:1])) concat_passes[7]++;
  assert property (@(posedge clk) {cyc[1:0]} == cyc[2:1]) inline_passes[7]++;

  always @(negedge clk)
    if (cyc == 9) begin
      foreach (concat_passes[i]) `checkd(concat_passes[i], inline_passes[i]);
      `checkd(inline_passes[0], 1);
      `checkd(inline_passes[2], 1);
      `checkd(inline_passes[4], 2);
      `checkd(inline_passes[6], 2);
      `checkd(inline_passes[7], 3);
    end

  // Reductions and bit counts of an untyped port use each actual argument's type
  bit signed [6:0] fn_s7;
  bit [64:0] fn_w65;
  int fn_passes[7];
  int fn_inline[7];

  always @(posedge clk) begin
    fn_s7 <= 7'(cyc * 23) - 7'sd40;
    fn_w65 <= {cyc[0], 32'(cyc * 3), 32'(cyc) << 30};
  end

  property fn_countones(w);
    @(posedge clk) $countones(w) > 2;
  endproperty

  property fn_onehot(w);
    @(posedge clk) $onehot(w) || $onehot0(w ^ 1);
  endproperty

  property fn_clog2(w);
    @(posedge clk) $clog2(w) > 4;
  endproperty

  property fn_reduce(w);
    @(posedge clk) &w || ^w || !(|w);
  endproperty

  property fn_chain(w);
    fn_countones(w);
  endproperty

  property fn_row(w[2]);
    @(posedge clk) &w[1];
  endproperty

  property fn_unused(w);
    @(posedge clk) $countbits(w, '1) == 1 && ~^w;
  endproperty

  assert property (fn_countones(fn_w65)) fn_passes[0]++;
  assert property (@(posedge clk) $countones(fn_w65) > 2) fn_inline[0]++;
  assert property (fn_onehot(fn_s7)) fn_passes[1]++;
  assert property (@(posedge clk) $onehot(fn_s7) || $onehot0(fn_s7 ^ 1)) fn_inline[1]++;
  assert property (fn_clog2(fn_w65)) fn_passes[2]++;
  assert property (@(posedge clk) $clog2(fn_w65) > 4) fn_inline[2]++;
  assert property (fn_reduce(fn_s7)) fn_passes[3]++;
  assert property (@(posedge clk) &fn_s7 || ^fn_s7 || !(|fn_s7)) fn_inline[3]++;
  assert property (fn_reduce(fn_w65)) fn_passes[4]++;
  assert property (@(posedge clk) &fn_w65 || ^fn_w65 || !(|fn_w65)) fn_inline[4]++;
  assert property (fn_chain(cyc[2:0])) fn_passes[5]++;
  assert property (@(posedge clk) $countones(cyc[2:0]) > 2) fn_inline[5]++;
  assert property (fn_row(rows)) fn_passes[6]++;
  assert property (@(posedge clk) &rows[1]) fn_inline[6]++;

  always @(negedge clk)
    if (cyc == 9) begin
      foreach (fn_passes[i]) `checkd(fn_passes[i], fn_inline[i]);
      `checkd(fn_inline[0], 6);
      `checkd(fn_inline[2], 7);
      `checkd(fn_inline[4], 5);
      `checkd(fn_inline[6], 2);
    end

  // Untyped port of a property declared after a sequence with a typed port
  bit toggle = 0;
  int seq_passes = 0;

  always @(posedge clk) toggle <= ~toggle;

  sequence typed_seq(bit a);
    a ##1 !a;
  endsequence

  property after_typed_seq(x);
    @(posedge clk) 1 |=> x != $past(x);
  endproperty

  assert property (@(posedge clk) toggle |-> typed_seq(toggle));
  assert property (after_typed_seq(toggle)) seq_passes++;

  always @(negedge clk) if (cyc == 9) `checkd(seq_passes, 8);

  // Untyped sequence formals take the type of each actual argument (IEEE 1800-2023 16.8.1)
  sequence seq_eq_ten(v);
    v == 10;
  endsequence
  sequence seq_msb(v);
    v[$bits(v)-1];
  endsequence
  sequence seq_swap(v, w);
    {v, w} == {w, v};
  endsequence
  sequence seq_neg(untyped v);
    v < 0;
  endsequence
  sequence seq_mixed(v, int w);
    v == w;
  endsequence
  sequence seq_after_signed(signed p, q);
    p && q != 0;
  endsequence
  sequence seq_nested(v);
    seq_eq_ten(v) ##1 v != 10;
  endsequence
  sequence seq_unused(v);
    |v ##1 &v ##1 seq_swap(v, !v);
  endsequence
  sequence seq_low_zero(v);
    {v, 1'b0} == 2'b10;
  endsequence
  property prop_low_zero(v);
    @(posedge clk) seq_low_zero(v);
  endproperty
  sequence seq_pair_ones(v);
    {v, v} == '1;
  endsequence
  property prop_pair_ones(v);
    @(posedge clk) seq_pair_ones(v);
  endproperty

  int ten = 0;
  logic [64:0] wide = 0;
  logic signed [6:0] narrow = 0;
  struct packed {
    logic [2:0] hi;
    logic [8:0] lo;
  } st = 0;
  int seq_fails[18];
  int expr_fails[18];

  always @(posedge clk) begin
    ten <= (cyc % 3 == 0) ? 10 : cyc;
    wide <= {cyc[1], 64'(cyc)};
    narrow <= 7'(cyc) - 7'd4;
    st <= {3'(cyc), 9'(cyc * 100)};
  end

  assert property (@(posedge clk) seq_eq_ten(ten)) else seq_fails[0]++;
  assert property (@(posedge clk) ten == 10) else expr_fails[0]++;
  assert property (@(posedge clk) seq_msb(wide)) else seq_fails[1]++;
  assert property (@(posedge clk) wide[64]) else expr_fails[1]++;
  assert property (@(posedge clk) seq_msb(narrow)) else seq_fails[2]++;
  assert property (@(posedge clk) narrow[6]) else expr_fails[2]++;
  assert property (@(posedge clk) seq_msb(st.lo)) else seq_fails[3]++;
  assert property (@(posedge clk) st.lo[8]) else expr_fails[3]++;
  assert property (@(posedge clk) seq_msb(ten[2:1])) else seq_fails[4]++;
  assert property (@(posedge clk) ten[2]) else expr_fails[4]++;
  assert property (@(posedge clk) seq_swap(st.hi, narrow[2:0])) else seq_fails[5]++;
  assert property (@(posedge clk) {st.hi, narrow[2:0]} == {narrow[2:0], st.hi})
  else expr_fails[5]++;
  assert property (@(posedge clk) seq_neg(narrow)) else seq_fails[6]++;
  assert property (@(posedge clk) narrow < 0) else expr_fails[6]++;
  assert property (@(posedge clk) seq_mixed(ten, 10)) else seq_fails[7]++;
  assert property (@(posedge clk) ten == 10) else expr_fails[7]++;
  assert property (@(posedge clk) seq_nested(ten)) else seq_fails[8]++;
  assert property (@(posedge clk) ten == 10 ##1 ten != 10) else expr_fails[8]++;
  assert property (@(posedge clk) seq_eq_ten(cyc + 7)) else seq_fails[9]++;
  assert property (@(posedge clk) cyc + 7 == 10) else expr_fails[9]++;
  assert property (prop_low_zero(ten[0])) else seq_fails[10]++;
  assert property (@(posedge clk) {ten[0], 1'b0} == 2'b10) else expr_fails[10]++;
  assume property (@(posedge clk) seq_eq_ten(ten)) else seq_fails[11]++;
  assume property (@(posedge clk) ten == 10) else expr_fails[11]++;
  assert property (@(posedge clk) seq_after_signed(1'b1, signed'(ten[0]))) else seq_fails[12]++;
  assert property (@(posedge clk) ten[0]) else expr_fails[12]++;
  assert property (prop_pair_ones(ten[3:0])) else seq_fails[13]++;
  assert property (@(posedge clk) {ten[3:0], ten[3:0]} == '1) else expr_fails[13]++;
  assert property (@(posedge clk) seq_msb(st)) else seq_fails[14]++;
  assert property (@(posedge clk) st[11]) else expr_fails[14]++;
  assert property (@(posedge clk) seq_typed_late(ten[3:0])) else seq_fails[15]++;
  assert property (@(posedge clk) ten[3:0] == 4'd10) else expr_fails[15]++;
  // A variable port is typed
  sequence seq_var(var v);
    v == 1'b1;
  endsequence
  assert property (@(posedge clk) seq_var(ten[0])) else seq_fails[16]++;
  assert property (@(posedge clk) ten[0]) else expr_fails[16]++;
  // A variable port of a property is untyped
  property prop_var(var v);
    @(posedge clk) v == 4'd10;
  endproperty
  assert property (prop_var(ten[3:0])) else seq_fails[17]++;
  assert property (@(posedge clk) ten[3:0] == 4'd10) else expr_fails[17]++;
  sequence seq_typed_late(bit [3:0] v);
    v == 4'd10;
  endsequence

  property prop_unused;
    @(posedge clk) seq_eq_ten(cyc);
  endproperty

  bit failure;
  untyped_in_checker check_toggle (toggle, clk, failure);

  always @(posedge clk) begin
    if (cyc == 10) begin
      `checkd(failure, 0);
      for (int i = 0; i < 18; ++i) `checkd(seq_fails[i], expr_fails[i]);
      $write("*-* All Finished *-*\n");
      $finish;
    end
  end
endmodule

checker untyped_in_checker (input bit sig, input bit clk, output bit failure);
  // Untyped port of a property declared in a checker with typed ports
  property flips(x);
    @(posedge clk) x |=> !x;
  endproperty

  assert property (flips(sig)) else failure = 1'b1;
endchecker

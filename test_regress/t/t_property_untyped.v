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

  bit failure;
  untyped_in_checker check_toggle (toggle, clk, failure);

  always @(posedge clk) begin
    if (cyc == 10) begin
      `checkd(failure, 0);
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

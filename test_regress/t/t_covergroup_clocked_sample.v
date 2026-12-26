// DESCRIPTION: Verilator: Test covergroup clocked (automatic) sampling
// Tests --no-timing (default) mode; see t_covergroup_auto_sample_timing for --timing variant.
// This file ONLY is placed into the Public Domain, for any use, without warranty.
// SPDX-FileCopyrightText: 2025 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

module t;
  bit clk;
  always #5 clk = ~clk;

  logic [1:0] data;

  // Covergroup with automatic sampling on posedge clk
  covergroup cg @(posedge clk);
    cp_data: coverpoint data {
      bins zero = {2'b00}; bins one = {2'b01}; bins two = {2'b10}; bins three = {2'b11};
    }
  endgroup

  cg cg_inst = new;

  // Covergroup sampled when an event is triggered
  event ev;
  covergroup cg_ev @(ev);
    cp_data: coverpoint data {
      bins zero = {2'b00}; bins one = {2'b01}; bins two = {2'b10}; bins three = {2'b11};
    }
  endgroup

  cg_ev cg_ev_inst = new;

  int cyc = 0;

  always @(posedge clk) begin
    cyc <= cyc + 1;

    // cg_ev sees 'data' from the previous cycle, so samples 'one', then 'two'
    if (cyc == 2 || cyc == 3) ->ev;

    case (cyc)
      0: data <= 2'b00;
      1: data <= 2'b01;
      2: data <= 2'b10;
      3: data <= 2'b11;
      4: begin
        $write("*-* All Finished *-*\n");
        $finish;
      end
    endcase

    // NOTE: NO manual .sample() call - relying on automatic sampling!
  end

  // A clocking event samples each time it occurs, but with type_option.strobe once per time
  // slot, at its end; a procedural sample() samples at once either way (IEEE 1800-2023 19.3)
  event ev_slot;
  logic [1:0] slot_data = 0;
  covergroup cg_slot @(ev_slot);
    cp_data: coverpoint slot_data {
      bins zero = {2'b00};
      bins one = {2'b01};
      bins two = {2'b10};
      bins three = {2'b11};
    }
  endgroup
  covergroup cg_strobe @(ev_slot);
    type_option.strobe = 1;
    cp_data: coverpoint slot_data {
      bins zero = {2'b00};
      bins one = {2'b01};
      bins two = {2'b10};
      bins three = {2'b11};
    }
  endgroup
  cg_slot cg_slot_inst = new;
  cg_strobe cg_strobe_inst = new;
  initial begin
    #2;
    slot_data = 1;
    ->ev_slot;
    #0;
    slot_data = 2;
    ->ev_slot;
    #0;
    slot_data = 3;
    #2;
    slot_data = 0;
    cg_strobe_inst.sample();
    slot_data = 1;
  end
endmodule

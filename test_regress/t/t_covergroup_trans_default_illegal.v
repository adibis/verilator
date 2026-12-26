// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// Test an illegal 'default sequence' bin, hit by a transition of no other bin

module t;
  covergroup cg with function sample (bit [1:0] v, bit armed);
    cp: coverpoint v {
      bins cycle = (0 => 1), (1 => 2), (2 => 0), (3 => 0);
      illegal_bins other = default sequence iff (armed);
    }
  endgroup

  cg inst = new;

  initial begin
    inst.sample(0, 1);
    inst.sample(1, 1);
    inst.sample(2, 1);
    inst.sample(3, 0);  // Not armed
    inst.sample(0, 1);
    inst.sample(1, 1);
    $display("No illegal transition.");
    inst.sample(3, 1);  // other
    $finish;
  end
endmodule

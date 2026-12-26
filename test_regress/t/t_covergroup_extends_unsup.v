// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// Unsupported forms of 'covergroup extends' (IEEE 1800-2023 19.4.1)

class base;
  bit [1:0] v;
  bit w;
  covergroup g1;
    cv: coverpoint v;
    cw: coverpoint w;
    x: cross cv, cw;
  endgroup
  function new();
    g1 = new;
  endfunction
endclass

class param_derived #(
    int P = 1
) extends base;
  covergroup extends g1;  // <--- Unsupported: in a parameterized class
  endgroup
endclass

class pbase #(
    int W = 2
);
  bit [W-1:0] v;
  covergroup g2;
    cv: coverpoint v;
  endgroup
  function new();
    g2 = new;
  endfunction
endclass

class pbase_derived extends pbase #(3);
  covergroup extends g2;  // <--- Unsupported: of a parameterized class
  endgroup
endclass

class overriding extends base;
  covergroup extends g1;
    cv: coverpoint v {  // <--- Unsupported: base cross x over it
      bins low = {[0 : 1]};
    }
  endgroup
endclass

module t;
  initial begin
    automatic overriding o = new;
    automatic param_derived #(2) d = new;
    automatic pbase_derived pd = new;
    o.g1.sample();
    // <--- Unsupported: of the base's model
    $display("%f", o.g1.cv.get_inst_coverage());
  end
endmodule

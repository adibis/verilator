// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// A 'covergroup extends' extends a covergroup of a base class (IEEE 1800-2023 19.4.1)

module t;
  bit [1:0] v;

  covergroup extends cg_outside;  // <--- Bad: outside a class
  endgroup

  class CgEmb;
    covergroup extends cg_empty;  // <--- Bad: of a class with no base class
    endgroup
  endclass

  class base;
    covergroup g1;
      cp: coverpoint v;
    endgroup
    function new();
      g1 = new;
    endfunction
  endclass

  class derived extends base;
    covergroup extends g2;  // <--- Bad: no base class has a covergroup 'g2'
    endgroup
  endclass
endmodule

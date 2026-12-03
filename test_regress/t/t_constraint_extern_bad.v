// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2024 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

class Packet;
  extern constraint missing_bad;
  class Inner;
  endclass
endclass

constraint Packet::missing_extern { }

constraint Packet::Inner::missing_inner { }

class Other;
  rand int x;
  extern constraint c;
endclass

constraint Other::c { x == 1; }

constraint Packet::Other::c { x == 2; }  // <--- Error

package Pkg;
endpackage

constraint Pkg::c { }  // <--- Error

module t;
endmodule

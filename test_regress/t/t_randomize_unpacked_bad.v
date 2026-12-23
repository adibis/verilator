// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2025 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

class ex;
  randc struct {logic m_x;} s;  // <--- Bad: randc illegal on unpacked struct
  randc struct {logic m_x;} s_fixed[2];  // <--- Bad: randc illegal on unpacked struct
  randc struct {logic m_x;} s_dyn[];  // <--- Bad: randc illegal on unpacked struct
  randc struct {logic m_x;} s_queue[$];  // <--- Bad: randc illegal on unpacked struct
  randc struct {logic m_x;} s_assoc[int];  // <--- Bad: randc illegal on unpacked struct
  typedef struct {logic m_x;} s_t;
  randc s_t s_typedef_queue[$];  // <--- Bad: randc illegal on unpacked struct

  randc struct packed {logic m_x;} p_s;  // Ok
endclass : ex

module foo;
  initial begin
    ex e;
    void'(e.randomize());
  end
endmodule

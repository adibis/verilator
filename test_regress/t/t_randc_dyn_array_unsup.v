// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

typedef bit [6:0] elem_t;
typedef bit [6:0] queue_t[$];
typedef enum bit [1:0] {
  RED,
  GREEN,
  BLUE
} enum_t;

class Cls;
  randc bit [6:0] m_queue[$];  // <--- Unsupported
  randc bit [6:0] m_dyn[];  // <--- Unsupported
  randc bit [6:0] m_assoc[int];  // <--- Unsupported
  randc bit [6:0] m_wild[*];  // <--- Unsupported
  randc bit [6:0] m_fixed_queue[2][$];  // <--- Unsupported
  randc elem_t m_typedef_elem_queue[$];  // <--- Unsupported
  randc queue_t m_typedef_queue;  // <--- Unsupported
  randc enum_t m_enum_queue[$];  // <--- Unsupported
  randc bit [6:0] m_fixed[3:1];  // Ok
  rand int unsigned m_x;
  constraint c_size {m_dyn.size() == 2;}
endclass

module t;
  initial begin
    Cls c;
    c = new;
    c.m_queue = '{1, 2, 3};
    c.m_queue.rand_mode(0);
    void'(c.randomize() with {m_x == m_queue.size();});
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkh(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got='h%x exp='h%x\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class Packet;
  rand int unsigned m_length;
  rand byte m_data[];
  rand byte m_mask[];

  constraint c_length { m_length inside {[1:16]}; }
endclass

class MultiArray;
  rand int unsigned m_len_a;
  rand int unsigned m_len_b;
  rand int m_arr_a[];
  rand int m_arr_b[];

  constraint c_lens {
    m_len_a inside {[2:8]};
    m_len_b inside {[3:10]};
  }
endclass

typedef bit [6:0] queue_t[$];

class QueueSample;
  rand queue_t data;
  constraint extent { data.size() == 2; }
endclass

class SizeRead;
  rand bit [6:0] q[$];
  rand int unsigned x;
endclass

class SizeBound;
  rand bit [6:0] a[];
endclass

class ReduceHeld;
  rand bit [6:0] a[];
  rand bit [6:0] x;
  constraint c_size {a.size() <= 5;}
endclass

class SizedOther;
  rand bit [6:0] b[];
  rand bit [6:0] q[$];
  rand int unsigned x;
  constraint c_size {
    b.size() == 2;
    foreach (b[i]) b[i] < 10;
  }
endclass

class StaticDistinct;
  static rand bit [4:0] s[];
  rand bit [2:0] w;
  constraint c_size {s.size() == 3;}
  function int solve_distinct();
    s.rand_mode(1);
    w.rand_mode(0);
    return randomize() with {unique {s};};
  endfunction
endclass

module t;
  initial begin
    automatic Packet pkt = new;
    automatic MultiArray ma = new;
    automatic int ok;

    // Scenario 1: single class with two dynamic arrays sized by one field
    repeat (5) begin
      ok = pkt.randomize() with {
        m_data.size == m_length;
        m_mask.size == m_length;
        foreach (m_mask[i]) m_mask[i] inside {8'h00, 8'hFF};
      };
      `checkh(ok, 1)
      `checkh(pkt.m_data.size(), pkt.m_length)
      `checkh(pkt.m_mask.size(), pkt.m_length)
      // Verify mask values are constrained
      for (int i = 0; i < pkt.m_mask.size(); i++) begin
        if (pkt.m_mask[i] !== 8'h00 && pkt.m_mask[i] !== 8'hFF) begin
          $write("%%Error: m_mask[%0d]=%0h not in {00, FF}\n", i, pkt.m_mask[i]);
          `stop;
        end
      end
    end

    // Scenario 2: two arrays with independent size constraints
    repeat (5) begin
      ok = ma.randomize() with {
        m_arr_a.size == m_len_a;
        m_arr_b.size == m_len_b;
      };
      `checkh(ok, 1)
      `checkh(ma.m_arr_a.size(), ma.m_len_a)
      `checkh(ma.m_arr_b.size(), ma.m_len_b)
    end

    for (int iteration = 0; iteration < 5; ++iteration) begin
      automatic QueueSample obj = new;
      ok = obj.randomize() with { data[0] == 7'(iteration + 17); };
      `checkh(ok, 1)
      `checkh(obj.data.size(), 2)
      `checkh(obj.data[0], 7'(iteration + 17))
    end

    // An array whose rand_mode is off keeps its size and values
    begin
      automatic SizeRead obj = new;
      obj.q = '{7'h11, 7'h22, 7'h33};
      obj.q.rand_mode(0);
      ok = obj.randomize() with {x == q.size();};
      `checkh(ok, 1)
      `checkh(obj.x, 3)
      `checkh(obj.q.size(), 3)
      `checkh(obj.q[2], 7'h33)
    end
    begin
      automatic SizeRead obj = new;
      obj.q = '{7'h11, 7'h22};
      ok = obj.randomize(x) with {x == q.size();};
      `checkh(ok, 1)
      `checkh(obj.x, 2)
      `checkh(obj.q.size(), 2)
    end
    begin
      automatic SizeBound obj = new;
      obj.a = '{7'h59, 7'h13, 7'h1d};
      obj.a.rand_mode(0);
      ok = obj.randomize() with {a.size() <= 100;};
      `checkh(ok, 1)
      `checkh(obj.a.size(), 3)
      `checkh(obj.a[1], 7'h13)
      ok = obj.randomize() with {a.size() == 4;};
      `checkh(ok, 0)
      `checkh(obj.a.size(), 3)
    end
    begin
      automatic ReduceHeld obj = new;
      obj.a = '{7'h59, 7'h13, 7'h1d};
      obj.a.rand_mode(0);
      ok = obj.randomize() with {x == a.sum() with (7'(item));};
      `checkh(ok, 1)
      `checkh(obj.x, 7'h09)
      `checkh(obj.a.size(), 3)
      `checkh(obj.a[0], 7'h59)
    end
    begin
      automatic SizedOther obj = new;
      obj.q = '{7'h11, 7'h22, 7'h33};
      obj.q.rand_mode(0);
      ok = obj.randomize() with {x == q.size();};
      `checkh(ok, 1)
      `checkh(obj.x, 3)
      `checkh(obj.q.size(), 3)
      `checkh(obj.b.size(), 2)
      `checkh(obj.b[1] < 10, 1)
      ok = obj.randomize() with {q.size() == 4;};
      `checkh(ok, 0)
      `checkh(obj.q.size(), 3)
    end

    // A static array with rand_mode on is solved while an object variable is off
    begin
      automatic StaticDistinct obj = new;
      ok = obj.solve_distinct();
      `checkh(ok, 1)
      `checkh(StaticDistinct::s.size(), 3)
      `checkh(StaticDistinct::s[0] != StaticDistinct::s[1], 1)
      `checkh(StaticDistinct::s[0] != StaticDistinct::s[2], 1)
      `checkh(StaticDistinct::s[1] != StaticDistinct::s[2], 1)
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2025 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class uvm_process_guard #(
    type T = int
);
  T m_context;
  extern function T get_context();
  extern function new(T ctxt);
endclass

// When this moves into class, note it's not uvm_process_guard#()::T
// but rather the T specific to the parameterized class
function uvm_process_guard::T uvm_process_guard::get_context();
  return this.m_context;
endfunction

function uvm_process_guard::new(uvm_process_guard::T ctxt);
  this.m_context = ctxt;
endfunction : new

class uvm_sequence_base;
  typedef uvm_process_guard#(uvm_sequence_base) m_guard_t;
endclass

class Outer;
  class Mid;
    typedef int U;
    class Inner;
      typedef bit [6:0] T;
      class Leaf;
        int v = 9;
      endclass
      extern function T dbl(T x);
      extern function Leaf leaf();
    endclass
    extern static function U inc(U x);
  endclass
endclass

// Return and port types qualified with the method's own nested class
function Outer::Mid::Inner::T Outer::Mid::Inner::dbl(Outer::Mid::Inner::T x);
  return x * 2;
endfunction

function Outer::Mid::Inner::Leaf Outer::Mid::Inner::leaf();
  Outer::Mid::Inner::Leaf l = new;
  return l;
endfunction

function Outer::Mid::U Outer::Mid::inc(Outer::Mid::U x);
  return x + 1;
endfunction

module t;
  initial begin
    uvm_sequence_base c;
    c = new;
    begin
      automatic Outer::Mid::Inner i = new;
      Outer::Mid::Inner::Leaf l;
      `checkd(i.dbl(7'd100), 72);
      l = i.leaf();
      `checkd(l.v, 9);
      `checkd(Outer::Mid::inc(41), 42);
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

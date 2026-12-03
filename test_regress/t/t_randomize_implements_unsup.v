// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

interface class I0;
endclass

interface class I1 extends I0;
  pure virtual function int get();
endclass

class Impl implements I1;
  rand bit [7:0] x;
  constraint c_x { x < 10; }
  virtual function int get();
    return int'(x);
  endfunction
endclass

typedef I1 i1_t;

typedef struct {rand I1 h;} handle_s;

typedef struct {rand I1 hq[$];} queue_s;

class Inner;
  rand I1 h;
endclass

class Holder;
  rand I1 h;
  rand i1_t ht;
  rand I0 h0;
  rand handle_s s;
  rand queue_s q;
  rand Inner in;
  rand Inner ins[2];
  rand Inner insq[$];
  rand I1 harr[2];  // Randomized as a direct array of handles
endclass

module t;
  initial begin
    automatic Holder hh = new;
    void'(hh.randomize());
  end
endmodule

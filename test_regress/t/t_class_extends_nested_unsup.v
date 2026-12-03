// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class Outer #(
    int N = 2
);
  class Inner;
    int m = N;
  endclass
endclass

class Plain extends Outer#()::Inner;  // <--- Unsupported
endclass

class Sized extends Outer#(5)::Inner;  // <--- Unsupported
endclass

class Mid;
  class Inner;
    class Leaf;
    endclass
  endclass
endclass

class Deep extends Mid::Inner::Leaf;  // <--- Unsupported
endclass

class Wrap #(
    int N = 2
);
  class Sub extends Outer#(N)::Inner;  // <--- Unsupported
  endclass
endclass

module t;
endmodule

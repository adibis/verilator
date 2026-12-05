// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2020 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

class Base1;
  extern task nodef();
  extern task nodef();  // <--- Error: duplicate
endclass

task Base1::noproto();  // <--- Error: Missing prototype
endtask

class Other;
  extern function int f();
endclass

function int Other::f();
  return 1;
endfunction

class Outer;
  class Inner;
  endclass
  static int notClass;
endclass

function int Outer::Other::f();  // <--- Error
  return 2;
endfunction

function int Outer::notClass::g();  // <--- Error
  return 3;
endfunction

function int Outer::Inner::Other::f();  // <--- Error
  return 4;
endfunction

function int Outer::Other::Inner::f();  // <--- Error
  return 5;
endfunction

module t;
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class Base;
  rand bit [3:0] value;
  static constraint static_con {value != 4'd0;}
endclass

class Derived extends Base;
  constraint static_con {value != 4'd1;}
endclass

class StaticBase;
  rand bit [3:0] value;
  static constraint static_con {value != 4'd0;}
endclass

class StaticDerived extends StaticBase;
  static constraint static_con {value != 4'd1;}
endclass

module t;
  initial begin
    automatic Base b = new;
    automatic StaticBase sb = new;
    b.constraint_mode(0);
    sb.constraint_mode(0);
  end
endmodule

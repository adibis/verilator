// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

class StaticBase;
  rand bit [3:0] value;
  static constraint static_con {value != 4'd0;}
endclass

class StaticDerived extends StaticBase;
  static constraint static_con {value != 4'd1;}
endclass

interface class Iface;
endclass

class Impl extends StaticDerived implements Iface;
endclass

module t;
  initial begin
    automatic StaticBase sb = new;
    automatic Impl im = new;
    automatic Iface i = im;
    sb.constraint_mode(0);
    i.constraint_mode(0);
  end
endmodule

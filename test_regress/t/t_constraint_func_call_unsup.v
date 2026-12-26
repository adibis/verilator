// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

class Helper;
  bit [7:0] offset = 1;

  function bit [7:0] get();
    return offset;
  endfunction

  function bit [7:0] add_offset(bit [7:0] m);
    return m + offset;
  endfunction
endclass

class Cls;
  rand bit [7:0] x;
  rand bit [7:0] y;
  rand bit [3:0] ra[2];
  Helper helper = new;

  function bit [7:0] complex_func(bit [7:0] m);
    if (m > 128) return m;
    else return m + 1;
  endfunction

  constraint c {x <= complex_func(y);}
  // Methods of another object read that object's members
  constraint c_other {x != helper.add_offset(y);}
  constraint c_other_with {(ra.sum() with (int'(item) + int'(helper.get()))) < 20;}
endclass

module t;
  Cls obj;

  initial begin
    obj = new;
    void'(obj.randomize());
  end
endmodule

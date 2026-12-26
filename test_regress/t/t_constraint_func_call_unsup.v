// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

class Cls;
  rand bit [7:0] x;
  rand bit [7:0] y;

  function bit [7:0] complex_func(bit [7:0] m);
    if (m > 128) return m;
    else return m + 1;
  endfunction

  constraint c {x <= complex_func(y);}
endclass

typedef struct {bit [7:0] x;} st_t;

class ClsBranch;
  rand bit [7:0] x;
  rand bit [7:0] y;

  function st_t branch_func(bit [7:0] m);
    st_t r;
    r.x = m;
    if (m > 128) r.x = m + 1;
    return r;
  endfunction

  constraint c {x == branch_func(y).x;}
endclass

class ClsLocal;
  rand bit [7:0] x;
  rand bit [7:0] y;

  function bit [7:0] local_func(bit [7:0] m);
    bit [7:0] t;
    t = m + 1;
    return t;
  endfunction

  constraint c {x == local_func(y);}
endclass

module t;
  Cls obj;
  ClsBranch objBranch;
  ClsLocal objLocal;

  initial begin
    obj = new;
    void'(obj.randomize());
    objBranch = new;
    void'(objBranch.randomize());
    objLocal = new;
    void'(objLocal.randomize());
  end
endmodule

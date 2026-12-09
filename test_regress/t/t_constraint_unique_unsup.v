// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2026 BRDR LIFE
// SPDX-License-Identifier: CC0-1.0

class C;
  rand bit [3:0] q[$];
  rand bit [3:0] arr[4];
  rand bit [3:0] x;
  rand bit sel;

  constraint sz {q.size() == 3;}
  // A container sized at run time has no element count to guard on
  constraint cond_dyn {
    if (sel) {
      unique {q};
    }
  }
  bit [3:0] state;
  bit [3:0] state_arr[2];
  randc bit [3:0] rc;
  rand bit [1:0][1:0] pk[2][2];
  rand bit [1:0][1:0] peer;
  // A scalar with an array under a condition or with a member other than a random variable,
  // and a randc scalar
  constraint cond_scalar {
    if (sel) {
      unique {x, arr};
    }
  }
  constraint state_scalar {unique {state, arr};}
  constraint state_array {unique {x, state_arr};}
  constraint randc_scalar {unique {rc, arr};}
  constraint row_scalar {unique {pk[0], peer};}
endclass

module t;
  initial begin
    automatic C c = new;
    void'(c.randomize());
  end
endmodule

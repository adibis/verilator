// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define check_range(gotv,minv,maxv) do if ((gotv) < (minv) || (gotv) > (maxv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d-%0d\n", `__FILE__,`__LINE__, (gotv), (minv), (maxv)); `stop; end while(0);
// verilog_format: on

// Test that rand variables used as array indices in constraints are treated
// as symbolic in the solver, not evaluated at C++ constraint setup time.

class RandArrayIndexTest;
  rand bit [1:0] idx;
  rand bit [7:0] data [4];
  rand bit [7:0] selected_value;

  constraint solve_order { solve idx before selected_value; }
  constraint value_match { selected_value == data[idx]; }
  constraint data_values {
    foreach (data[i]) {
      data[i] inside {[8'd10:8'd50]};
    }
  }
endclass

// Cast index into a random dynamic array and queue
class RandDynIndexCastTest;
  rand bit [1:0] idx;
  rand bit [7:0] dyn[];
  rand bit [7:0] q[$];
  rand bit [7:0] dyn_value;
  rand bit [7:0] q_value;

  constraint sizes { dyn.size() == 4; q.size() == 4; }
  constraint value_match {
    dyn_value == dyn[int'(idx)];
    q_value == q[32'(idx)];
  }
endclass

// Narrow index into a random dynamic array and queue
class RandDynIndexNarrowTest;
  rand bit [2:0] idx;
  rand byte sidx;
  bit [1:0] state_idx = 2;
  rand bit [6:0] dyn[];
  rand bit [6:0] q[$];
  rand bit [6:0] value;

  constraint sizes { dyn.size() == 5; q.size() == 5; idx < 5; sidx inside {[0:4]}; }
  constraint value_match {
    dyn[idx] == value;
    q[sidx] != value;
    q[state_idx] == 7'd3;
    unique {dyn[sidx], q[idx], value};
  }
endclass

typedef struct {
  bit [3:0] tag;
} InnerStruct;

typedef struct {
  InnerStruct inner;
} MiddleStruct;

typedef struct {
  MiddleStruct mid;
} OuterStruct;

// Doubly-nested struct field in a rand array (issue #8961)
class RandNestedStructIndexTest;
  int idx = 2;
  rand MiddleStruct arr[4];
  rand OuterStruct deep[4];
  constraint c { arr[idx].inner.tag == 4'h5; }
  constraint c_deep { deep[idx + 1].mid.inner.tag == 4'h6; }
endclass

module t;
  initial begin
    int randomize_result;
    RandNestedStructIndexTest sobj;
    static RandArrayIndexTest obj = new();
    RandDynIndexCastTest cobj;
    RandDynIndexNarrowTest nobj;
    bit [4:0] seen_idx;
    repeat (20) begin
      randomize_result = obj.randomize();
      `checkd(randomize_result, 1);
      `checkd(obj.selected_value, obj.data[obj.idx]);
      `check_range(obj.selected_value, 8'd10, 8'd50)
    end
    cobj = new();
    repeat (20) begin
      randomize_result = cobj.randomize();
      `checkd(randomize_result, 1);
      `checkd(cobj.dyn_value, cobj.dyn[cobj.idx]);
      `checkd(cobj.q_value, cobj.q[cobj.idx]);
    end
    nobj = new();
    seen_idx = '0;
    repeat (20) begin
      randomize_result = nobj.randomize();
      `checkd(randomize_result, 1);
      `checkd(nobj.dyn[nobj.idx], nobj.value);
      `checkd(nobj.q[nobj.sidx] != nobj.value, 1'b1);
      `checkd(nobj.q[2], 7'd3);
      `checkd(nobj.dyn[nobj.sidx] != nobj.q[nobj.idx], 1'b1);
      `checkd(nobj.dyn[nobj.sidx] != nobj.value, 1'b1);
      `checkd(nobj.q[nobj.idx] != nobj.value, 1'b1);
      seen_idx[nobj.idx] = 1'b1;
    end
    `checkd($countones(seen_idx) > 1, 1'b1);
    sobj = new();
    repeat (20) begin
      randomize_result = sobj.randomize();
      `checkd(randomize_result, 1);
      `checkd(sobj.arr[sobj.idx].inner.tag, 4'h5);
      `checkd(sobj.deep[sobj.idx + 1].mid.inner.tag, 4'h6);
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

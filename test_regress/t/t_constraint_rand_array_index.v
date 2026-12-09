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

class RandDynIndexWidthTest;
  rand bit [1:0] idx;
  rand bit signed [2:0] sidx;
  bit [2:0] sel = 3'd3;
  rand bit [6:0] dyn[];
  rand bit [6:0] q[$];

  constraint sizes { dyn.size() == 4; q.size() == 5; }
  constraint ranges { sidx >= 0; sidx < 5; }
  constraint value_match {
    dyn[idx] == 7'd99;
    dyn[sel] == 7'd96;
    q[sidx] == 7'd98;
  }
endclass

class RandDynIndexBoundsTest;
  rand bit signed [3:0] sidx;
  rand bit [4:0] uidx;
  bit signed [2:0] st;
  rand bit [6:0] dyn[];
  rand bit [6:0] q[$];
  rand bit [6:0] dv, qv, sv;

  constraint sizes { dyn.size() == 6; q.size() == 6; }
  constraint fill {
    foreach (dyn[i]) dyn[i] == 7'(i + 10);
    foreach (q[i]) q[i] == 7'(i + 20);
  }
  constraint reads { dv == dyn[sidx]; qv == q[uidx]; sv == dyn[st]; }
endclass

typedef struct {
  bit [3:0] f;
} GateElem;

class GateItem;
  rand bit [6:0] vals[];
  function new;
    vals = new[2];
  endfunction
endclass

// Wide, dormant and never-called reads; conditional, soft and relational sizes
class RandDynIndexGateTest;
  rand bit [2:0] k;
  rand int j;
  rand int n;
  rand bit [6:0] rv, rw;
  rand bit [6:0] q[$];
  rand bit [6:0] pre[];
  rand bit [3:0] rows[$][2];
  rand bit [6:0] rm[];
  rand GateElem ua[4];
  rand GateItem h;
  rand GateItem items[2];
  rand bit [6:0] q1[$], q2[$], q3[$], q4[$], q5[$], q6[$], q7[$], q8[$];
  rand bit [1:0] b[2];
  bit g = 1;

  constraint sizes { q.size() == 4; rows.size() == 2; rm.size() == 3; }
  constraint wide { j >= 0; j < 4; rw == q[j]; }
  constraint dormant {
    rv == pre[k];
    rows[k][0] == 4'd1;
    rv == rm[k];
    rv == h.vals[k];
    items[1].vals[k] == 7'd2;
    items[k[0]].vals[0] == 7'd2;
    ua[k[1:0]].f == 4'(q[k]);
  }
  constraint s1 { n > 1; n < 5; q1.size() == n; }
  constraint s2 { 5 == q2.size(); }
  constraint s3 { soft q3.size() == 4; }
  constraint s4 { if (g) q4.size() == 3; }
  constraint s5 { foreach (b[i]) q5.size() == 2; }
  constraint s6 { g -> q6.size() == 1; }
  constraint s7 { q7.size() == 2; }
  constraint s8 { q8.size() >= 1; q8.size() <= 3; }

  function new;
    pre = new[3];
    h = new;
    foreach (items[i]) items[i] = new;
  endfunction
  function int unused_inline();
    return randomize() with { rv == q[k]; };
  endfunction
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

// Non-random index expressions into queue and dynamic array element members
typedef struct {rand bit [6:0] x;} StateIdxElem;

class StateIdxItem;
  rand bit [6:0] x;
endclass

class StateIdxExprTest;
  int k = 0;
  rand StateIdxElem sq[$];
  rand StateIdxItem dh[];
  constraint c {
    sq[k + 1].x == 7'd5;
    dh[k * 2 + 1].x == 7'd6;
  }
  function new;
    sq = '{'{7'd1}, '{7'd2}};
    dh = new[2];
    foreach (dh[i]) dh[i] = new;
  endfunction
endclass

module t;
  initial begin
    int randomize_result;
    RandNestedStructIndexTest sobj;
    static RandArrayIndexTest obj = new();
    RandDynIndexCastTest cobj;
    RandDynIndexWidthTest wobj;
    RandDynIndexBoundsTest bobj;
    RandDynIndexGateTest gobj;
    bit [3:0] idx_seen;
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
    wobj = new();
    repeat (20) begin
      randomize_result = wobj.randomize();
      `checkd(randomize_result, 1);
      `checkd(wobj.dyn[wobj.idx], 7'd99);
      `checkd(wobj.dyn[3], 7'd96);
      `checkd(wobj.q[wobj.sidx], 7'd98);
      idx_seen[wobj.idx] = 1'b1;
    end
    `checkd($countones(idx_seen), 3);
    bobj = new();
    repeat (20) begin
      bobj.st = -3'sd1;
      randomize_result = bobj.randomize() with { sidx == -4'sd2; uidx == 5'd20; };
      `checkd(randomize_result, 1);
      `checkd(bobj.dv, 7'd0);
      `checkd(bobj.qv, 7'd0);
      `checkd(bobj.sv, 7'd0);
      bobj.st = 3'sd2;
      randomize_result = bobj.randomize() with { sidx == 4'sd5; uidx == 5'd3; };
      `checkd(randomize_result, 1);
      `checkd(bobj.dv, 7'd15);
      `checkd(bobj.qv, 7'd23);
      `checkd(bobj.sv, 7'd12);
      randomize_result = bobj.randomize();
      `checkd(randomize_result, 1);
      `checkd(bobj.dv, (bobj.sidx >= 0 && bobj.sidx < 6) ? 7'(bobj.sidx + 10) : 7'd0);
      `checkd(bobj.qv, (bobj.uidx < 6) ? 7'(bobj.uidx + 20) : 7'd0);
    end
    gobj = new();
    gobj.dormant.constraint_mode(0);
    gobj.s7.constraint_mode(1);
    gobj.rm.rand_mode(1);
    repeat (5) begin
      randomize_result = gobj.randomize();
      `checkd(randomize_result, 1);
      `checkd(gobj.rw, gobj.q[gobj.j]);
      `check_range(gobj.q1.size(), 2, 4)
      `checkd(gobj.q2.size(), 5);
      `checkd(gobj.q3.size(), 4);
      `checkd(gobj.q4.size(), 3);
      `checkd(gobj.q5.size(), 2);
      `checkd(gobj.q6.size(), 1);
      `checkd(gobj.q7.size(), 2);
      `check_range(gobj.q8.size(), 1, 3)
    end
    sobj = new();
    repeat (20) begin
      randomize_result = sobj.randomize();
      `checkd(randomize_result, 1);
      `checkd(sobj.arr[sobj.idx].inner.tag, 4'h5);
      `checkd(sobj.deep[sobj.idx + 1].mid.inner.tag, 4'h6);
    end
    begin
      automatic StateIdxExprTest eobj = new;
      randomize_result = eobj.randomize();
      `checkd(randomize_result, 1);
      `checkd(eobj.sq[1].x, 5);
      `checkd(eobj.dh[1].x, 6);
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

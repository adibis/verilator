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

// Random index into non-random arrays
class NonRandPoolTest;
  rand int id;
  bit used[16];
  constraint c { id inside {[0:15]}; !used[id]; }
endclass

class NonRandRangeTest;
  rand int di;
  rand int ai;
  rand bit [2:0] oob;
  rand bit [1:0] wi;
  bit [6:0] desc[7:3] = '{7'd1, 7'h2b, 7'd3, 7'h2b, 7'd5};
  bit [6:0] asc[3:7] = '{7'd1, 7'd2, 7'h2b, 7'd4, 7'd5};
  bit [64:0] wide[3] = '{65'h1_0000_0000_0000_0001, 65'h3, 65'h1_ffff_ffff_ffff_fffe};
  constraint c {
    di inside {[3:7]};
    desc[di] == 7'h2b;
    ai inside {[3:7]};
    asc[ai] + 7'd1 == 7'h2c;
    desc[oob] == 0;
  }
endclass

class Table;
  bit [32:0] values[4] = '{33'h0_0000_0007, 33'h1_0000_0009, 33'h0_0000_0009, 33'h0_0000_0001};
endclass

class NonRandHandleTest;
  rand bit [1:0] idx;
  Table tbl = new;
  constraint c { tbl.values[idx][3:0] == 4'h9; }
endclass

class RandModeOffTest;
  rand int idx;
  rand bit [6:0] arr[5];
  rand bit [2:0] perm[5];
  constraint c {
    idx inside {[0:4]};
    foreach (perm[k]) perm[k] < 5;
    arr[idx] == 7'h2b;
    arr[perm[idx]] == 7'h2b;
  }
endclass

typedef struct {bit [3:0] f;} UnpackedElem;
class NonRandHolder;
  bit used[2];
endclass

// Unsupported shapes, legal while their constraints are off
class NonRandUnsupTest;
  rand int i;
  rand int x;
  UnpackedElem elems[3];
  NonRandHolder holders[2];
  int keyed[int];
  int pending[$];
  constraint c_elem { elems[i].f == 4'd7; }
  constraint c_holder { holders[i].used[0] == 1; }
  constraint c_key { keyed[int'({<<{i}})] == 1; keyed[pending[i]] == 1; }
  constraint c_x { x inside {[1:9]}; }
endclass

// Random index into non-random associative arrays
class NonRandAssocTest;
  rand int idx;
  bit en;
  bit [1:0] a[int];
  constraint cc { idx inside {[0:3]}; a[idx] == 0; }
  constraint cg { en -> a[idx + 1] == 3; }
  function new();
    a[0] = 1;
    a[1] = 1;
    a[2] = 0;
    a[3] = 1;
  endfunction
endclass

class NonRandAssocKeyTest;
  rand byte bi;
  rand longint li;
  rand bit [99:0] wi;
  rand bit [2:0] di;
  rand bit [2:0] ei;
  bit [6:0] ab[byte];
  bit [64:0] al[longint];
  bit [6:0] aw[bit [99:0]];
  bit [6:0] dflt[bit [2:0]];
  bit [6:0] empty[bit [2:0]];
  constraint c {
    ab[bi] == 7'h2b;
    al[li] == 65'h1_0000_0000_0000_0005;
    aw[wi] == 7'h2b;
    dflt[di] == 7'd9;
    empty[ei] == 0;
  }
  function new();
    ab[-3] = 7'h2b;
    ab[3] = 7'h2a;
    ab[4] = 7'h2b;
    al[3] = 65'h5;
    al[64'h1_0000_0003] = 65'h1_0000_0000_0000_0005;
    aw[5] = 7'h2b;
    aw[100'h8_0000_0000_0000_0000_0000_0005] = 7'h2b;
    aw[100'h8_0000_0000_0000_0000_0000_0006] = 7'h2a;
    dflt = '{default: 7'd9};
    dflt[1] = 7'd1;
    dflt[2] = 7'd9;
  endfunction
endclass

class NonRandAssocUpdateTest;
  rand int idx;
  int n;
  bit [3:0] a[int];
  constraint c { a[idx] == 4'hb; }
  function void pre_randomize();
    a.delete(n - 1);
    a[n] = 4'hb;
  endfunction
endclass

module t;
  initial begin
    int randomize_result;
    RandNestedStructIndexTest sobj;
    static RandArrayIndexTest obj = new();
    RandDynIndexCastTest cobj;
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
    sobj = new();
    repeat (20) begin
      randomize_result = sobj.randomize();
      `checkd(randomize_result, 1);
      `checkd(sobj.arr[sobj.idx].inner.tag, 4'h5);
      `checkd(sobj.deep[sobj.idx + 1].mid.inner.tag, 4'h6);
    end
  end

  initial begin
    static NonRandPoolTest obj = new;
    int ok;
    int seen[int];
    repeat (16) begin
      ok = obj.randomize();
      `checkd(ok, 1);
      `checkd(obj.used[obj.id], 0);
      obj.used[obj.id] = 1;
      seen[obj.id] = 1;
    end
    `checkd(seen.num(), 16);
  end

  initial begin
    static NonRandRangeTest obj = new;
    int ok;
    int seen_desc[int];
    int seen_oob[int];
    repeat (40) begin
      ok = obj.randomize();
      `checkd(ok, 1);
      `checkd(obj.desc[obj.di], 7'h2b);
      `checkd(obj.ai, 5);
      `checkd(obj.oob < 3, 1);
      `checkd(obj.desc[obj.oob], 0);
      seen_desc[obj.di] = 1;
      seen_oob[int'(obj.oob)] = 1;
    end
    `checkd(seen_desc.num(), 2);
    `checkd(seen_oob.num() > 1, 1);
    ok = obj.randomize() with { di == 4; wide[wi] == 65'h1_ffff_ffff_ffff_fffe; };
    `checkd(ok, 1);
    `checkd(obj.di, 4);
    `checkd(obj.wi, 2);
  end

  initial begin
    static NonRandHandleTest obj = new;
    int ok;
    int seen[int];
    repeat (20) begin
      ok = obj.randomize();
      `checkd(ok, 1);
      `check_range(obj.idx, 1, 2);
      seen[int'(obj.idx)] = 1;
    end
    `checkd(seen.num(), 2);
  end

  initial begin
    static RandModeOffTest obj = new;
    int ok;
    repeat (5) begin
      obj.arr.rand_mode(1);
      ok = obj.randomize();
      `checkd(ok, 1);
      `checkd(obj.arr[obj.idx], 7'h2b);
      `checkd(obj.arr[obj.perm[obj.idx]], 7'h2b);
      obj.arr = '{7'd1, 7'd2, 7'd3, 7'd4, 7'h2b};
      obj.arr.rand_mode(0);
      ok = obj.randomize();
      `checkd(ok, 1);
      `checkd(obj.idx, 4);
      `checkd(obj.perm[4], 4);
      `checkd(obj.arr[2], 7'd3);
    end
    obj.arr = '{7'h2b, 7'd1, 7'd2, 7'd3, 7'h2b};
    obj.perm = '{3'd4, 3'd0, 3'd0, 3'd0, 3'd1};
    obj.perm.rand_mode(0);
    ok = obj.randomize();
    `checkd(ok, 1);
    `checkd(obj.idx, 0);
  end

  initial begin
    static bit [3:0] table4[6] = '{4'd1, 4'd8, 4'd2, 4'd3, 4'd8, 4'd4};
    int idx;
    int ok;
    int seen[int];
    repeat (20) begin
      ok = std::randomize(idx) with { idx inside {[0:5]}; table4[idx] == 4'd8; };
      `checkd(ok, 1);
      `checkd(table4[idx], 4'd8);
      seen[idx] = 1;
    end
    `checkd(seen.num(), 2);
  end

  initial begin
    static NonRandUnsupTest obj = new;
    int ok;
    obj.c_elem.constraint_mode(0);
    obj.c_holder.constraint_mode(0);
    obj.c_key.constraint_mode(0);
    repeat (5) begin
      ok = obj.randomize();
      `checkd(ok, 1);
      `check_range(obj.x, 1, 9);
    end
  end

  initial begin
    static NonRandAssocTest obj = new;
    int ok;
    repeat (8) begin
      ok = obj.randomize();
      `checkd(ok, 1);
      `checkd(obj.idx, 2);
    end
    obj.en = 1;
    obj.a[0] = 0;
    obj.a[1] = 3;
    repeat (5) begin
      ok = obj.randomize();
      `checkd(ok, 1);
      `checkd(obj.idx, 0);
    end
  end

  initial begin
    static NonRandAssocKeyTest obj = new;
    int ok;
    int seen_b[int];
    int seen_d[int];
    int seen_e[int];
    repeat (40) begin
      ok = obj.randomize();
      `checkd(ok, 1);
      `checkd(obj.ab[obj.bi], 7'h2b);
      `checkd(obj.li, 64'h1_0000_0003);
      `checkd(obj.aw[obj.wi], 7'h2b);
      `checkd(obj.dflt[obj.di], 7'd9);
      `checkd(obj.di != 1, 1);
      seen_b[int'(obj.bi)] = 1;
      seen_d[int'(obj.di)] = 1;
      seen_e[int'(obj.ei)] = 1;
    end
    `checkd(seen_b.num(), 2);
    `checkd(seen_d.num() > 2, 1);
    `checkd(seen_e.num() > 2, 1);
    `checkd(obj.dflt.num(), 2);
    `checkd(obj.empty.num(), 0);
    ok = obj.randomize() with { bi > 0; wi != 5; };
    `checkd(ok, 1);
    `checkd(obj.bi, 4);
    `checkd(obj.wi, 100'h8_0000_0000_0000_0000_0000_0005);
  end

  initial begin
    static NonRandAssocUpdateTest obj = new;
    int ok;
    for (int i = 0; i < 5; ++i) begin
      obj.n = 10 + i;
      ok = obj.randomize();
      `checkd(ok, 1);
      `checkd(obj.idx, 10 + i);
      `checkd(obj.a.num(), 1);
    end
  end

  initial begin
    static bit [4:0] table5[int] = '{-7: 5'd9, 2: 5'd1, 40: 5'd9};
    int idx;
    int ok;
    int seen[int];
    repeat (20) begin
      ok = std::randomize(idx) with { table5[idx] == 5'd9; };
      `checkd(ok, 1);
      `checkd(table5[idx], 5'd9);
      seen[idx] = 1;
    end
    `checkd(seen.num(), 2);
  end

  initial begin
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

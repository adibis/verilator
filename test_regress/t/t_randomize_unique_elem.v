// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// Test unique constraint on explicit array element subsets (IEEE 18.5.9).
// bit [3:0] keeps the value space small so collisions are near-certain
// without proper constraint enforcement.

class UniqueElemSubset;
  rand bit [3:0] arr[10];

  constraint unique_subset_con {unique {arr[2], arr[3], arr[4], arr[5], arr[6]};}

  function new();
  endfunction

  function bit check_unique();
    for (int i = 2; i <= 6; i++) begin
      for (int j = i + 1; j <= 6; j++) begin
        if (arr[i] == arr[j]) return 0;
      end
    end
    return 1;
  endfunction
endclass

class UniqueElemFour;
  rand bit [3:0] data[8];

  constraint unique_data_con {unique {data[1], data[2], data[3], data[4]};}

  function new();
  endfunction

  function bit check_unique();
    for (int i = 1; i <= 4; i++) begin
      for (int j = i + 1; j <= 4; j++) begin
        if (data[i] == data[j]) return 0;
      end
    end
    return 1;
  endfunction
endclass

class UniqueElemSingle;
  rand bit [3:0] val[4];
  rand bit [3:0] row1[2][1];

  constraint unique_single_con {unique {val[0]};}
  constraint unique_row1_con {unique {row1[1]};}

  function new();
  endfunction
endclass

// Each row of a fixed-size multidimensional array holds distinct values
class UniqueRowForeach;
  rand bit [4:0] grid[3][3];
  constraint c1 {foreach (grid[i, j]) grid[i][j] inside {[1 : 9]};}
  constraint c2 {foreach (grid[i]) unique {grid[i]};}
endclass

class UniqueRowConst;
  rand bit [6:0] g[3:1][2:5];
  constraint c1 {foreach (g[i, j]) g[i][j] < 4;}
  constraint c2 {unique {g[2]};}
endclass

class UniqueRowPigeonhole;
  rand bit [4:0] grid[3][3];
  constraint c1 {foreach (grid[i, j]) grid[i][j] inside {[1 : 2]};}
  constraint c2 {foreach (grid[i]) unique {grid[i]};}
endclass

class UniqueRowCond;
  rand bit en;
  rand bit [2:0] g[2][3];
  constraint c1 {foreach (g[i, j]) g[i][j] < 3;}
  constraint c2 {
    if (en) unique {g[1]};
    else g[1][0] == g[1][1];
  }
endclass

class UniqueRowStatic;
  static rand bit [2:0] g[2][2];
  rand bit [2:0] x;
  constraint c {unique {g[1]}; x == 1;}
endclass

class UniqueRowOffset;
  rand bit [2:0] g[-2:0][3];
  constraint c1 {foreach (g[i, j]) g[i][j] < 3;}
  constraint c2 {foreach (g[i]) unique {g[i]};}
endclass

class RowIndexHolder;
  int idx;
  function int get();
    return idx;
  endfunction
endclass

class UniqueRowNullIndex;
  rand bit [1:0] g[1][2];
  rand bit x;
  RowIndexHolder h;
  bit gate;
  function int held_idx();
    return h.idx;
  endfunction
  virtual function int some_idx();
    return 0;
  endfunction
  constraint c {
    if (gate) unique {g[h.idx]};
    else x == 1;
  }
  constraint c2 {
    if (gate) {
      unique {g[held_idx()]};
      unique {g[h.get()]};
      unique {g[some_idx()]};
    }
  }
endclass

class UniqueRowNullIndexOverride extends UniqueRowNullIndex;
  virtual function int some_idx();
    return h.idx;
  endfunction
endclass

// Rows at indices computed from state before the solve, also by a function
class UniqueRowStateIndex;
  rand bit [2:0] g[3][3];
  int k = 1;
  function int two();
    return 2;
  endfunction
  constraint c1 {foreach (g[i, j]) g[i][j] < 3;}
  constraint c2 {
    unique {g[2 * k]};
    unique {g[two() + two() - 3]};
  }
endclass

// Rows at a random index, or at one from a random draw
class UniqueRowOtherIndex;
  rand bit [2:0] g[3][3];
  rand bit [1:0] ri;
  constraint c {
    ri < 3;
    unique {g[ri]};
    unique {g[$urandom_range(2, 0)]};
  }
endclass

typedef struct packed {
  bit [1:0] a;
  bit b;
} row_elem_t;

class RowArrayHolder;
  rand bit [2:0] g[2][3];
endclass

// A row of an array whose rand_mode is used
class UniqueRowMode;
  rand bit [2:0] g[2][3];
  constraint c1 {foreach (g[i, j]) g[i][j] < 3;}
  constraint c2 {unique {g[1]};}
endclass

// Rows of packed structures, and rows of a member object's array
class UniqueRowAggregate;
  rand row_elem_t p[2][3];
  rand RowArrayHolder s = new;
  constraint c {
    unique {p[1]};
    unique {s.g[1]};
  }
endclass

class UniqueRowStaticInline;
  static rand bit [1:0] g[1][2];
  rand bit x;
  constraint c {x == 1;}
endclass

class UniqueElemRandcIndex;
  randc bit [1:0] rc;
  rand bit [2:0] arr[4];
  rand bit [2:0] b;

  constraint unique_randc_index_con {unique {arr[rc], b};}
endclass

// Constant slices: '+:', '-:', descending and ascending ranges, and a slice of a row
class UniqueSlice;
  rand bit [2:0] a[8];
  rand bit [2:0] b[7:0];
  rand bit [2:0] d[1:8];
  rand bit [2:0] g[3][6];
  constraint c {
    unique {a[2+:4]};
    unique {b[5-:4]};
    unique {d[3:6]};
    unique {g[1][1:4]};
  }
endclass

class UniqueSlicePigeonhole;
  rand bit [2:0] a[8];
  constraint c {
    foreach (a[i]) a[i] < 3;
    unique {a[1+:4]};
  }
endclass

class UniqueSliceState;
  rand bit x;
  bit [1:0] s[4];
  constraint c {unique {s[0:2]};}
endclass

module t;
  function automatic bit distinct4(bit [2:0] e0, bit [2:0] e1, bit [2:0] e2, bit [2:0] e3);
    return e0 != e1 && e0 != e2 && e0 != e3 && e1 != e2 && e1 != e3 && e2 != e3;
  endfunction

  UniqueElemSubset ues;
  UniqueElemFour uef;
  UniqueElemSingle uesgl;
  UniqueElemRandcIndex ueri;

  initial begin
    int randomize_result;
    ues = new();
    repeat (20) begin
      randomize_result = ues.randomize();
      `checkd(randomize_result, 1);
      `checkd(ues.check_unique(), 1);
    end

    uef = new();
    repeat (20) begin
      randomize_result = uef.randomize();
      `checkd(randomize_result, 1);
      `checkd(uef.check_unique(), 1);
    end

    uesgl = new();
    repeat (5) begin
      randomize_result = uesgl.randomize();
      `checkd(randomize_result, 1);
    end

    begin
      automatic UniqueRowForeach urf = new;
      repeat (20) begin
        randomize_result = urf.randomize();
        `checkd(randomize_result, 1);
        foreach (urf.grid[i]) begin
          `checkd(urf.grid[i][0] != urf.grid[i][1], 1);
          `checkd(urf.grid[i][0] != urf.grid[i][2], 1);
          `checkd(urf.grid[i][1] != urf.grid[i][2], 1);
        end
      end
    end

    begin
      automatic UniqueRowConst urc = new;
      automatic int dups = 0;
      repeat (20) begin
        randomize_result = urc.randomize();
        `checkd(randomize_result, 1);
        for (int a = 2; a <= 5; a++) begin
          for (int b = a + 1; b <= 5; b++) begin
            `checkd(urc.g[2][a] != urc.g[2][b], 1);
            if (urc.g[1][a] == urc.g[1][b]) dups++;
          end
        end
      end
      // Other rows stay unconstrained
      `checkd(dups > 0, 1);
    end

    begin
      automatic UniqueRowPigeonhole urp = new;
      randomize_result = urp.randomize();
      `checkd(randomize_result, 0);
    end

    begin
      automatic UniqueRowCond urd = new;
      automatic int ens = 0;
      repeat (40) begin
        randomize_result = urd.randomize();
        `checkd(randomize_result, 1);
        if (urd.en) begin
          ens++;
          `checkd(urd.g[1][0] != urd.g[1][1], 1);
          `checkd(urd.g[1][0] != urd.g[1][2], 1);
          `checkd(urd.g[1][1] != urd.g[1][2], 1);
        end else begin
          `checkd(urd.g[1][0], urd.g[1][1]);
        end
      end
      `checkd(ens > 0 && ens < 40, 1);
    end

    begin
      automatic UniqueRowOffset uro = new;
      repeat (20) begin
        randomize_result = uro.randomize() with {unique {g[-1]};};
        `checkd(randomize_result, 1);
        foreach (uro.g[i]) begin
          `checkd(uro.g[i][0] != uro.g[i][1], 1);
          `checkd(uro.g[i][0] != uro.g[i][2], 1);
          `checkd(uro.g[i][1] != uro.g[i][2], 1);
        end
      end
    end

    begin
      automatic UniqueRowNullIndexOverride urn = new;
      urn.g.rand_mode(1);
      randomize_result = urn.randomize();
      `checkd(randomize_result, 1);
      `checkd(urn.x, 1);
    end

    begin
      automatic UniqueRowStaticInline usi = new;
      automatic bit en = 0;
      usi.g.rand_mode(0);
      randomize_result = usi.randomize() with {
        if (en) {
          unique {g[0]};
        }
      };
      `checkd(randomize_result, 1);
      `checkd(usi.x, 1);
    end

    begin
      automatic UniqueRowStatic urs = new;
      UniqueRowStatic::g = '{'{0, 0}, '{0, 1}};
      urs.g.rand_mode(0);
      randomize_result = urs.randomize();
      `checkd(randomize_result, 1);
      `checkd(urs.x, 1);
      `checkd(UniqueRowStatic::g[1][1], 1);
    end

    begin
      automatic UniqueRowStateIndex usx = new;
      repeat (20) begin
        randomize_result = usx.randomize();
        `checkd(randomize_result, 1);
        for (int r = 1; r <= 2; r++) begin
          `checkd(usx.g[r][0] != usx.g[r][1], 1);
          `checkd(usx.g[r][0] != usx.g[r][2], 1);
          `checkd(usx.g[r][1] != usx.g[r][2], 1);
        end
      end
    end

    begin
      automatic UniqueRowOtherIndex uoi = new;
      automatic UniqueRowAggregate ura = new;
      randomize_result = uoi.randomize();
      `checkd(randomize_result, 1);
      randomize_result = ura.randomize();
      `checkd(randomize_result, 1);
    end

    begin
      automatic UniqueRowMode urm = new;
      urm.g.rand_mode(1);
      repeat (20) begin
        randomize_result = urm.randomize();
        `checkd(randomize_result, 1);
        `checkd(urm.g[1][0] != urm.g[1][1], 1);
        `checkd(urm.g[1][0] != urm.g[1][2], 1);
        `checkd(urm.g[1][1] != urm.g[1][2], 1);
      end
      // With its rand_mode off the row holds state, which must be distinct too
      urm.g.rand_mode(0);
      urm.g[1] = '{0, 0, 1};
      randomize_result = urm.randomize();
      `checkd(randomize_result, 0);
      urm.g[1] = '{0, 2, 1};
      randomize_result = urm.randomize();
      `checkd(randomize_result, 1);
    end

    ueri = new();
    repeat (20) begin
      randomize_result = ueri.randomize();
      `checkd(randomize_result, 1);
      if (ueri.arr[ueri.rc] == ueri.b) `stop;
    end

    begin
      automatic UniqueSlice usl = new;
      automatic int dups = 0;
      repeat (20) begin
        randomize_result = usl.randomize();
        `checkd(randomize_result, 1);
        `checkd(distinct4(usl.a[2], usl.a[3], usl.a[4], usl.a[5]), 1);
        `checkd(distinct4(usl.b[2], usl.b[3], usl.b[4], usl.b[5]), 1);
        `checkd(distinct4(usl.d[3], usl.d[4], usl.d[5], usl.d[6]), 1);
        `checkd(distinct4(usl.g[1][1], usl.g[1][2], usl.g[1][3], usl.g[1][4]), 1);
        if (usl.a[0] == usl.a[1] || usl.b[6] == usl.b[7] || usl.d[1] == usl.d[2]) dups++;
      end
      `checkd(dups > 0, 1);
    end

    begin
      automatic UniqueSlicePigeonhole uslp = new;
      randomize_result = uslp.randomize();
      `checkd(randomize_result, 0);
    end

    begin
      automatic UniqueSliceState uss = new;
      uss.s = '{0, 1, 2, 2};
      randomize_result = uss.randomize();
      `checkd(randomize_result, 1);
      uss.s[0] = 1;
      randomize_result = uss.randomize();
      `checkd(randomize_result, 0);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

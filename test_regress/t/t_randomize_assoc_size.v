// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

module t;

  // String-key associative array with size constraint
  class StringKeyTest;
    rand int data[string];
    constraint c_size {data.size() == 3;}
  endclass

  // Int-key associative array with size constraint
  class IntKeyTest;
    rand bit [7:0] values[int];
    constraint c_size {values.size() == 2;}
  endclass

  class SizeStateTest;
    rand bit [6:0] v[int];
    bit [6:0] w[int];
    rand int n;
    rand int m;
    rand int k;
    constraint c_size {
      n == v.size();
      m == w.size();
      k == v.num() + w.num();
    }
  endclass

  class KeyObj;
  endclass

  class KeyKindsTest;
    rand int wc[*];
    rand int hk[KeyObj];
    rand int nw;
    rand int nh;
    constraint c_size {
      nw == wc.size();
      nh == hk.size();
    }
  endclass

  class ElemSizeTest;
    rand bit [6:0] e[int];
    rand int n;
    constraint c_size {
      n == e.size() + 1;
      foreach (e[k]) e[k] inside {[10 : 99]};
      unique {e};
    }
  endclass

  class DistSizeTest;
    rand bit [6:0] a[int];
    rand bit [6:0] x;
    bit en;
    constraint c_dist {if (en) (x + 7'(a.size())) dist {7'd10 := 1};}
  endclass

  initial begin
    automatic StringKeyTest str_obj = new();
    automatic IntKeyTest int_obj = new();
    automatic int rand_ok;

    // String-key: pre-populate 3 entries to match constraint
    str_obj.data["x"] = 0;
    str_obj.data["y"] = 0;
    str_obj.data["z"] = 0;

    rand_ok = str_obj.randomize();
    `checkd(rand_ok, 1);
    `checkd(str_obj.data.size(), 3);

    // Int-key: pre-populate 2 entries to match constraint
    int_obj.values[10] = 0;
    int_obj.values[20] = 0;

    rand_ok = int_obj.randomize();
    `checkd(rand_ok, 1);
    `checkd(int_obj.values.size(), 2);

    begin
      SizeStateTest st;
      st = new();
      st.v[1] = 0;
      st.v[2] = 0;
      st.v[3] = 0;
      st.w[5] = 0;
      st.w[6] = 0;
      rand_ok = st.randomize();
      `checkd(rand_ok, 1);
      `checkd(st.n, 3);
      `checkd(st.m, 2);
      `checkd(st.k, 5);
      rand_ok = st.randomize() with {n == 4;};
      `checkd(rand_ok, 0);
      `checkd(st.v.size(), 3);
    end

    begin
      KeyKindsTest kt;
      KeyObj k1;
      KeyObj k2;
      kt = new();
      k1 = new();
      k2 = new();
      kt.wc["a"] = 0;
      kt.wc[7] = 0;
      kt.hk[k1] = 0;
      kt.hk[k2] = 0;
      kt.hk[null] = 0;
      rand_ok = kt.randomize();
      `checkd(rand_ok, 1);
      `checkd(kt.nw, 2);
      `checkd(kt.nh, 3);
      rand_ok = kt.randomize() with {nw == wc.size() + 1;};
      `checkd(rand_ok, 0);
    end

    begin
      ElemSizeTest et;
      bit [6:0] first;
      bit varied;
      et = new();
      et.e[-4] = 0;
      et.e[9] = 0;
      repeat (10) begin
        rand_ok = et.randomize();
        `checkd(rand_ok, 1);
        `checkd(et.n, 3);
        `checkd(et.e.size(), 2);
        foreach (et.e[k]) if (et.e[k] < 10 || et.e[k] > 99) `stop;
        if (et.e[-4] == et.e[9]) `stop;
        if (first != 0 && et.e[9] != first) varied = 1;
        first = et.e[9];
      end
      `checkd(varied, 1);
    end

    begin
      DistSizeTest dt;
      dt = new();
      dt.a[4] = 7'd12;
      dt.a.rand_mode(0);
      rand_ok = dt.randomize();
      `checkd(rand_ok, 1);
      dt.c_dist.constraint_mode(0);
      dt.en = 1;
      rand_ok = dt.randomize();
      `checkd(rand_ok, 1);
      `checkd(dt.a[4], 12);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end

endmodule

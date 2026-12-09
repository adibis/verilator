// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// Scalar members of a 'unique' set differ from each other and from every
// element of the array members (IEEE 1800-2023 18.5.4).

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0)
// verilog_format: on

typedef enum bit [2:0] {
  E1 = 1,
  E2 = 2,
  E4 = 4,
  E6 = 6,
  E7 = 7
} e_t;

class Issue;
  rand bit [1:0] a;
  rand bit [1:0] b;
  rand bit [1:0] arr[2];
  constraint c_unique {unique {a, b, arr};}
endclass

class Many;
  rand bit [4:0] s0, s1, s2, s3, s4, s5, s6, s7, s8, s9;
  rand bit [4:0] s10, s11, s12, s13, s14, s15, s16, s17, s18, s19;
  rand bit [4:0] arr[7:1];
  constraint c {
    unique {s0, s1, s2, s3, s4, s5, s6, s7, s8, s9, arr,
            s10, s11, s12, s13, s14, s15, s16, s17, s18, s19};
  }
endclass

class Mixed;
  rand int s;
  rand int t;
  rand int d[];
  rand int q[$];
  rand e_t e;
  rand e_t ea[3];
  constraint c_size {
    d.size() == 2;
    q.size() == 1;
  }
  constraint c_range {
    s inside {[-3 : 1]};
    t inside {[-3 : 1]};
    foreach (d[i]) d[i] inside {[-3 : 1]};
    foreach (q[i]) q[i] inside {[-3 : 1]};
  }
  constraint c_int {unique {s, d, t, q};}
  constraint c_enum {unique {ea, e};}
endclass

class Base;
  rand bit [6:0] a;
  rand bit [6:0] arr[3];
  constraint c_range {
    a < 5;
    foreach (arr[i]) arr[i] < 5;
  }
endclass

class Derived extends Base;
  rand bit [6:0] b;
  constraint c_range_b {b < 5;}
  constraint c_unique {unique {a, arr, b};}
endclass

class Frozen;
  rand bit [6:0] a[int];
  rand bit [6:0] x;
  constraint c_x {x inside {[12 : 14]};}
  constraint c_unique {unique {a, x};}
  function new;
    a[3] = 7'd12;
    a[-4] = 7'd13;
  endfunction
endclass

class InForeach;
  rand bit [2:0] a;
  rand bit [2:0] arr[7];
  rand bit sel[2];
  constraint c {foreach (sel[i]) unique {a, arr};}
endclass

module t;
  function automatic bit distinct(int vals[$]);
    foreach (vals[i]) for (int j = i + 1; j < vals.size(); ++j) if (vals[i] == vals[j]) return 0;
    return 1;
  endfunction

  initial begin
    begin
      Issue obj;
      int ok;
      int seen[bit [1:0]];
      obj = new;
      repeat (20) begin
        ok = obj.randomize();
        `checkd(ok, 1);
        `checkd(distinct('{int'(obj.a), int'(obj.b), int'(obj.arr[0]), int'(obj.arr[1])}), 1);
        seen[obj.a] = 1;
      end
      `checkd(seen.num() > 1, 1);
      ok = obj.randomize() with {a == arr[1];};
      `checkd(ok, 0);
    end
    begin
      Many obj;
      int ok;
      int vals[$];
      obj = new;
      repeat (5) begin
        ok = obj.randomize();
        `checkd(ok, 1);
        vals = '{int'(obj.s0), int'(obj.s1), int'(obj.s2), int'(obj.s3), int'(obj.s4),
                 int'(obj.s5), int'(obj.s6), int'(obj.s7), int'(obj.s8), int'(obj.s9),
                 int'(obj.s10), int'(obj.s11), int'(obj.s12), int'(obj.s13), int'(obj.s14),
                 int'(obj.s15), int'(obj.s16), int'(obj.s17), int'(obj.s18), int'(obj.s19)};
        foreach (obj.arr[i]) vals.push_back(int'(obj.arr[i]));
        `checkd(distinct(vals), 1);
      end
    end
    begin
      Mixed obj;
      int ok;
      int vals[$];
      obj = new;
      repeat (20) begin
        ok = obj.randomize();
        `checkd(ok, 1);
        vals = '{obj.s, obj.t};
        foreach (obj.d[i]) vals.push_back(obj.d[i]);
        foreach (obj.q[i]) vals.push_back(obj.q[i]);
        `checkd(vals.size(), 5);
        `checkd(distinct(vals), 1);
        `checkd(obj.e inside {E1, E2, E4, E6, E7}, 1);
        vals = '{int'(obj.e)};
        foreach (obj.ea[i]) vals.push_back(int'(obj.ea[i]));
        `checkd(distinct(vals), 1);
      end
    end
    begin
      Derived obj;
      int ok;
      obj = new;
      repeat (10) begin
        ok = obj.randomize();
        `checkd(ok, 1);
        `checkd(obj.a + obj.b + obj.arr[0] + obj.arr[1] + obj.arr[2], 10);
        `checkd(distinct('{int'(obj.a), int'(obj.b), int'(obj.arr[0]), int'(obj.arr[1]),
                           int'(obj.arr[2])}), 1);
      end
      obj.a = 2;
      obj.a.rand_mode(0);
      repeat (10) begin
        ok = obj.randomize();
        `checkd(ok, 1);
        `checkd(obj.a, 2);
        `checkd(distinct('{int'(obj.a), int'(obj.b), int'(obj.arr[0]), int'(obj.arr[1]),
                           int'(obj.arr[2])}), 1);
      end
      obj.a.rand_mode(1);
      obj.c_unique.constraint_mode(0);
      ok = obj.randomize() with {a == arr[2];};
      `checkd(ok, 1);
      obj.c_unique.constraint_mode(1);
      ok = obj.randomize() with {a == arr[2];};
      `checkd(ok, 0);
    end
    begin
      InForeach obj;
      int ok;
      int vals[$];
      obj = new;
      repeat (10) begin
        ok = obj.randomize();
        `checkd(ok, 1);
        vals = '{int'(obj.a)};
        foreach (obj.arr[i]) vals.push_back(int'(obj.arr[i]));
        `checkd(distinct(vals), 1);
      end
    end
    begin
      Base obj;
      int ok;
      bit [2:0] x;
      bit [2:0] y;
      bit [2:0] ys[6];
      int vals[$];
      obj = new;
      repeat (10) begin
        ok = obj.randomize() with {unique {arr, a};};
        `checkd(ok, 1);
        `checkd(distinct('{int'(obj.a), int'(obj.arr[0]), int'(obj.arr[1]), int'(obj.arr[2])}), 1);
        ok = std::randomize(x, y, ys) with {unique {x, ys, y};};
        `checkd(ok, 1);
        vals = '{int'(x), int'(y)};
        foreach (ys[i]) vals.push_back(int'(ys[i]));
        `checkd(distinct(vals), 1);
      end
    end
    // A scalar differs from the values of a frozen array
    begin
      Frozen obj;
      int ok;
      obj = new;
      obj.a.rand_mode(0);
      repeat (10) begin
        ok = obj.randomize();
        `checkd(ok, 1);
        `checkd(obj.x, 14);
        `checkd(obj.a[3], 12);
      end
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2026
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); $stop; end while(0);
// verilog_format: on
`define check_rand(cl, field, cond) \
begin \
  automatic longint prev_result; \
  automatic int ok; \
  if (!bit'(cl.randomize())) $stop; \
  prev_result = longint'(field); \
  if (!(cond)) $stop; \
  repeat(20) begin \
    longint result; \
    if (!bit'(cl.randomize())) $stop; \
    result = longint'(field); \
    if (!(cond)) $stop; \
    if (result != prev_result) ok = 1; \
    prev_result = result; \
  end \
  if (ok != 1) $stop; \
end

class SizeElemQ;
  rand int q[$];
  constraint c {
    q.size() > 1;
    q.size() < 6;
    q[0] > 100;
    q[1] == q[0] + 1;
  }
endclass

class SizeElemQ2;
  rand int q[$];
  rand int min_sz;
  constraint c {
    min_sz inside {[2:4]};
    q.size() == min_sz;
    foreach (q[i]) q[i] inside {[10:20]};
    q[0] != q[q.size() - 1];
  }
endclass

class SizeElemDynArr;
  rand int da[];
  constraint c {
    da.size() inside {[3:5]};
    da[0] < 50;
    da[da.size() - 1] > 50;
    foreach (da[i]) da[i] inside {[1:100]};
  }
endclass

// Constraints that hold over the solved size of an array (IEEE 1800-2023 18.5.7.1): a foreach
// whose body reads only state, and an element read at a position that is not random
class SizeForeachState;
  rand int rd[];
  int sd[4] = '{7, 7, 8, 7};
  constraint c {
    rd.size() inside {[1 : 3]};
    foreach (rd[i]) sd[i] inside {7};
  }
endclass

typedef struct {
  rand bit f;
  rand bit [3:0] g;
} elem_st_t;

class ElemIdx;
  int idx = 2;
endclass

class SizeElemState;
  ElemIdx h;
  rand elem_st_t s[];
  constraint c_size {s.size() == 3;}
  constraint c_elem {h != null -> s[h.idx].f;}
endclass

// A reduction reads elements by position
class SizeElemSumWith;
  rand int da[];
  int na[3];
  constraint c_size {
    da.size() == 2;
    da[0] == 1;
    da[1] == 2;
  }
  constraint c_sum {(na.sum() with (da[item.index])) == 3;}
endclass

// The size and an element constrained in one expression
class SizeAndElemOne;
  rand bit [7:0] q[];
  constraint c {q.size() == 3 && q[0] == 8'd1;}
endclass

// Soft element constraints, one of them overridden
class SizeElemSoft;
  rand bit [7:0] q[];
  constraint c_size {q.size() == 3;}
  constraint c_soft {foreach (q[i]) soft q[i] == 8'd9;}
  constraint c_hard {q[1] == 8'd4;}
endclass

// Every element of an array resized to none has a zero-weight dist
class SizeZeroDist;
  rand int q[];
  constraint c {
    foreach (q[i]) {
      q[i] dist {0 := 0};
    }
  }
endclass

module t;
  initial begin
    automatic SizeElemQ obj = new;
    automatic SizeElemQ2 obj2 = new;
    automatic SizeElemDynArr obj3 = new;

    `check_rand(obj, obj.q[0],
                obj.q.size() > 1 && obj.q.size() < 6 && obj.q[0] > 100 && obj.q[1] == obj.q[0] + 1);

    `check_rand(obj2, obj2.q[0],
                obj2.min_sz inside {[2:4]}
                && obj2.q.size() == obj2.min_sz
                && obj2.q[0] inside {[10:20]}
                && obj2.q[obj2.q.size() - 1] inside {[10:20]}
                && obj2.q[0] != obj2.q[obj2.q.size() - 1]);

    `check_rand(
        obj3, obj3.da[0],
        obj3.da.size() inside {[3 : 5]} && obj3.da[0] < 50 && obj3.da[obj3.da.size()-1] > 50);

    begin
      automatic SizeForeachState fs = new;
      automatic int ok;
      automatic int solved = 0;
      repeat (20) begin
        ok = fs.randomize();
        if (ok == 1) begin
          `checkd(fs.rd.size() <= 2, 1);
          solved++;
        end
      end
      `checkd(solved > 0, 1);
    end

    begin
      automatic SizeElemState es = new;
      automatic int ok;
      es.h = new;
      repeat (8) begin
        ok = es.randomize();
        `checkd(ok, 1);
        `checkd(es.s.size(), 3);
        `checkd(es.s[2].f, 1'b1);
      end
    end

    begin
      automatic SizeElemSumWith sw = new;
      sw.da = '{1, 2};
      repeat (4) begin
        `checkd(sw.randomize(), 1);
        `checkd(sw.da.size(), 2);
        `checkd(sw.da[0], 1);
        `checkd(sw.da[1], 2);
      end
    end

    begin
      automatic SizeAndElemOne se = new;
      repeat (4) begin
        `checkd(se.randomize(), 1);
        `checkd(se.q.size(), 3);
        `checkd(se.q[0], 1);
      end
    end

    begin
      automatic SizeElemSoft ss = new;
      repeat (4) begin
        `checkd(ss.randomize(), 1);
        `checkd(ss.q.size(), 3);
        `checkd(ss.q[0], 9);
        `checkd(ss.q[1], 4);
        `checkd(ss.q[2], 9);
      end
    end

    begin
      automatic SizeZeroDist zd = new;
      automatic int ok;
      repeat (4) begin
        zd.q = new[2];
        ok = zd.randomize() with {q.size() == 0;};
        `checkd(ok, 1);
        `checkd(zd.q.size(), 0);
      end
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

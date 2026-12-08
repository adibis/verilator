// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// Each draw differs from the previous one
class FrameItem;
  rand bit [7:0] frame[4][4];
  bit [7:0] last_frame[4][4];
  bit has_prev;
  constraint c {if (has_prev) frame != last_frame;}
  function void post_randomize();
    last_frame = frame;
    has_prev = 1;
  endfunction
endclass

class EqState;
  rand bit [6:0] f[3:1][2:4];
  bit [6:0] g[3:1][2:4];
  constraint c {g == f;}
endclass

// Only the middle element is free, so the inequality must make it differ
class NeqState;
  rand bit [4:0] f[0:2];
  bit [4:0] g[0:2] = '{5'd3, 5'd17, 5'd30};
  constraint c {f != g; f[0] == g[0]; f[2] == g[2];}
endclass

class RandPair;
  rand bit [2:0] f[3];
  rand bit [2:0] g[3];
  constraint c {f != g;}
endclass

// Equal in every declared element, so the inequality has no solution
class NeqUnsat;
  rand bit [3:0] f[2];
  rand bit [3:0] g[2];
  constraint c {f != g; foreach (f[i]) f[i] == g[i];}
endclass

// Opposite directions compare elements in the same left-to-right position, also when soft
class Reversed;
  rand bit [6:0] f[1:0][3:1];
  bit [6:0] g[0:1][1:3] = '{'{7'd1, 7'd2, 7'd3}, '{7'd4, 7'd5, 7'd6}};
  rand bit [6:0] h[2:1][1:3];
  bit [6:0] k[2:1][3:1] = '{'{7'd1, 7'd2, 7'd3}, '{7'd4, 7'd5, 7'd6}};
  rand bit [6:0] m[1:0][1:3];
  bit [6:0] n[0:1][1:3] = '{'{7'd1, 7'd2, 7'd3}, '{7'd4, 7'd5, 7'd6}};
  constraint c {f == g; h == k; soft m == n;}
endclass

typedef enum bit [1:0] {
  E0,
  E1,
  E2
} e_t;

class UBase;
endclass
class UInner extends UBase;
  rand bit [3:0] arr[2], k;
endclass

// Frozen, state, enum, unique, function, conditional, rand array, mode-changing and text operands
class Unchanged;
  static rand bit [6:0] sf[2];
  bit [6:0] sg[2];
  rand bit [3:0] x, y, r[2][2], p[2], pr[1:0], q[2];
  bit [3:0] s1[2] = '{4'd1, 4'd2}, s2[2] = '{4'd1, 4'd2};
  rand e_t ef[2];
  e_t eg[2];
  rand struct packed {e_t e; bit b;} sa[2], sb[2];
  rand UInner ui = new;
  constraint frozen {sf == sg;}
  constraint states {if (s1 == s2) x == 4'd7; y == x;}
  constraint u {unique {r[0], x};}
  constraint pq {p == q;}
  constraint dormant {ef == eg; p == pr && sa == sb && same(p, q); p == (x > 4'd0 ? q : s1);
                      ui.arr == p; q == r[x[0]]; soft p != q && s1[x[0]] == 4'd1;}
  function bit same(bit [3:0] a[2], bit [3:0] b[2]);
    return a == b;
  endfunction
endclass

class Plain;
  rand bit [6:0] f[2][3];
endclass

class Inner;
  rand bit [3:0] arr[3];
endclass

typedef struct packed {
  bit [1:0] a;
  bit b;
} t_t;
typedef struct {rand bit [3:0] arr[2];} st_t;

// Rows, object and struct members, packed-struct elements, a large array and a row past the end
class Forms;
  rand bit [3:0] rf[2], big[300];
  bit [3:0] rows[3][2] = '{'{4'd1, 4'd2}, '{4'd3, 4'd4}, '{4'd5, 4'd6}}, bigs[300];
  bit [3:0] hs[3] = '{4'd5, 4'd6, 4'd7};
  rand Inner h = new;
  rand t_t ta[2];
  t_t tb[2] = '{'{2'd1, 1'b0}, '{2'd2, 1'b1}};
  rand st_t s;
  bit [3:0] sg[2] = '{4'd9, 4'd10};
  constraint c {
    rf == rows[1];
    big != bigs;
    foreach (big[i]) if (i > 0) big[i] == bigs[i];
    h.arr == hs;
    ta == tb;
    s.arr == sg;
  }
endclass

class SoftBase;
  rand bit [3:0] f[4];
  static rand bit [3:0] sb;
endclass

// Disabling the soft constraints of another variable keeps the soft compares of a shadowed array
class SoftPair extends SoftBase;
  rand bit [3:0] f[4];
  rand bit [3:0] g[4];
  rand bit [3:0] x;
  constraint s {soft f != g; soft !(f != g); soft x == 4'd3;}
  constraint h {foreach (f[i]) f[i] inside {[0 : 1]};}
endclass

class EqBase;
  rand bit [3:0] y;
endclass

// An integral array equal to an enum state array
class EqDerived extends EqBase;
  rand bit [1:0] f[2];
  e_t g[2] = '{E2, E1};
  constraint c {f == g;}
endclass

class ModeInner;
  rand bit [4:0] arr[3];
endclass

// Operands whose rand_mode or an argument list makes them state at run time
class ModeArrays;
  rand ModeInner mi = new;
  rand bit [4:0] f[2:0], h[2:0], e[3];
  rand bit [4:0] g[1:0][2:0], k[1:0][2:0];
  constraint c {f == h; g == k; mi.arr == e;}
endclass

class ModeBase;
  rand bit [4:0] y;
endclass

// Arrays of a class whose base has rand_mode, without a rand_mode of their own
class ModeDerived extends ModeBase;
  rand bit [4:0] p[2], q[2];
  constraint c {p == q;}
endclass

module t;
  initial begin
    int randomize_result;
    begin
      automatic FrameItem item = new;
      bit [7:0] prev[4][4];
      repeat (10) begin
        prev = item.frame;
        randomize_result = item.randomize();
        `checkd(randomize_result, 1);
        `checkd(item.frame != prev, 1);
      end
    end
    begin
      automatic EqState obj = new;
      repeat (5) begin
        foreach (obj.g[i, j]) obj.g[i][j] = 7'($urandom);
        randomize_result = obj.randomize();
        `checkd(randomize_result, 1);
        `checkd(obj.f == obj.g, 1);
      end
    end
    begin
      automatic NeqState obj = new;
      int seen[bit [4:0]];
      repeat (20) begin
        randomize_result = obj.randomize();
        `checkd(randomize_result, 1);
        `checkd(obj.f[0] == 5'd3 && obj.f[2] == 5'd30, 1);
        `checkd(obj.f[1] != 5'd17, 1);
        seen[obj.f[1]] = 1;
      end
      `checkd(seen.size() > 1, 1);
    end
    begin
      automatic RandPair obj = new;
      repeat (20) begin
        randomize_result = obj.randomize();
        `checkd(randomize_result, 1);
        `checkd(obj.f != obj.g, 1);
      end
    end
    begin
      automatic NeqUnsat obj = new;
      randomize_result = obj.randomize();
      `checkd(randomize_result, 0);
    end
    begin
      automatic Reversed obj = new;
      randomize_result = obj.randomize();
      `checkd(randomize_result, 1);
      `checkd(obj.f[1][3] == 7'd1 && obj.f[0][1] == 7'd6, 1);
      `checkd(obj.h[2][1], 7'd1);
      `checkd(obj.h[1][3], 7'd6);
      `checkd(obj.m[1][1], 7'd1);
      `checkd(obj.m[0][3], 7'd6);
    end
    begin
      automatic Unchanged obj = new;
      Unchanged::sf = '{7'd9, 7'd5};
      obj.sg = '{7'd9, 7'd5};
      Unchanged::sf.rand_mode(0);
      obj.ui.k.rand_mode(1);
      obj.u.constraint_mode(0);
      obj.dormant.constraint_mode(0);
      randomize_result = obj.randomize();
      `checkd(randomize_result, 1);
      `checkd(Unchanged::sf == obj.sg, 1);
      `checkd(obj.x == 4'd7 && obj.y == 4'd7, 1);
      `checkd(obj.p == obj.q, 1);
    end
    begin
      automatic Plain obj = new;
      bit [6:0] g[2][3];
      g = '{'{7'd1, 7'd2, 7'd3}, '{7'd4, 7'd5, 7'd6}};
      randomize_result = obj.randomize() with {f == g;};
      `checkd(randomize_result, 1);
      `checkd(obj.f == g, 1);
      randomize_result = obj.randomize() with {
        f != g;
        foreach (f[i, j]) (i != 1 || j != 1) -> f[i][j] == g[i][j];
      };
      `checkd(randomize_result, 1);
      `checkd(obj.f[1][1] != 7'd5, 1);
      randomize_result = obj.randomize() with {soft f == g; disable soft f;};
      `checkd(randomize_result, 1);
      randomize_result = obj.randomize() with {soft !(f != g) && ((f != g) != 1'b1);};
      `checkd(randomize_result, 1);
      `checkd(obj.f == g, 1);
    end
    begin
      automatic Forms obj = new;
      foreach (obj.bigs[i]) obj.bigs[i] = 4'(i);
      randomize_result = obj.randomize();
      `checkd(randomize_result, 1);
      `checkd(obj.rf == obj.rows[1], 1);
      `checkd(obj.big[0] != obj.bigs[0], 1);
      `checkd(obj.h.arr == obj.hs && obj.ta == obj.tb && obj.s.arr == obj.sg, 1);
      // verilator lint_off SELRANGE
      randomize_result = obj.randomize() with {rf == rows[7];};
      // verilator lint_on SELRANGE
      `checkd(randomize_result, 0);
    end
    begin
      bit [5:0] f[2];
      bit [5:0] g[2];
      g = '{6'd7, 6'd8};
      randomize_result = std::randomize(f) with {f == g;};
      `checkd(randomize_result, 1);
      `checkd(f == g, 1);
    end
    begin
      automatic SoftPair obj = new;
      SoftBase::sb.rand_mode(1);
      repeat (20) begin
        randomize_result = obj.randomize() with {disable soft x;};
        `checkd(randomize_result, 1);
        `checkd(obj.f == obj.g, 1);
      end
    end
    begin
      automatic EqDerived obj = new;
      randomize_result = obj.randomize();
      `checkd(randomize_result, 1);
      `checkd(obj.f[0] == 2'd2 && obj.f[1] == 2'd1, 1);
    end
    begin
      automatic ModeArrays obj = new;
      obj.h = '{5'd1, 5'd2, 5'd3};
      obj.k = '{'{5'd4, 5'd5, 5'd6}, '{5'd7, 5'd8, 5'd9}};
      obj.e = '{5'd1, 5'd2, 5'd3};
      randomize_result = obj.randomize(f, g, mi);
      `checkd(randomize_result, 1);
      `checkd(obj.f == obj.h && obj.g == obj.k && obj.mi.arr == obj.e, 1);
      obj.h.rand_mode(0);
      obj.mi.arr.rand_mode(0);
      obj.h = '{5'd11, 5'd12, 5'd13};
      randomize_result = obj.randomize();
      `checkd(randomize_result, 1);
      `checkd(obj.f == obj.h && obj.h[2] == 5'd11 && obj.g == obj.k && obj.e[0] == 5'd1, 1);
    end
    begin
      automatic ModeDerived obj = new;
      obj.y.rand_mode(0);
      randomize_result = obj.randomize();
      `checkd(randomize_result, 1);
      `checkd(obj.p == obj.q, 1);
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

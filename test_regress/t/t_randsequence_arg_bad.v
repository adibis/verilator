// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

module t;
  typedef enum bit [6:0] {
    A = 2,
    B = 4
  } e_t;

  class Cls;
  endclass

  initial begin
    bit [6:0] raw;
    string s;
    Cls c;
    integer ig;
    raw = 4;
    s = "a";
    c = new;
    randsequence(main)
      main: to_enum(raw) to_int(s) to_int(c) to_arr(raw) to_ref(ig);
      void to_enum(e_t v): { $display("%0d", v); };
      void to_int(int v): { $display("%0d", v); };
      void to_arr(int v[3]): { $display("%0d", v[0]); };
      void to_ref(ref int v): { v = 1; };
    endsequence
    $finish;
  end

  typedef struct {int x;} s_t;
  s_t st, sa[0:1];
  e_t ea[0:1];
  byte ba[2];
  int ia[2];
  initial begin
    randsequence(main)
      main: to_enum(st) to_dyn(ba) to_str_q(ia) to_ref_ea(ea) to_ref_sa(sa) to_ref8(ba[0]);
      void to_enum(e_t v): { $display("%0d", v); };
      void to_dyn(int v[]): { $display("%p", v); };
      void to_str_q(string v[$]): { $display("%p", v); };
      void to_ref_ea(ref bit [6:0] v[1:2]): { $display("%p", v); };
      void to_ref_sa(ref s_t v[1:2]): { $display("%p", v); };
      void to_ref8(ref bit [7:0] v): { v = 1; };
    endsequence
  end
endmodule

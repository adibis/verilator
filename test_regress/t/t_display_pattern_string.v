// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// An array of strings prints as a pattern of its elements, each as %p of a string
// (IEEE 1800-2023 21.2.1.7), under any format, as other unpacked arrays do, also in
// constant expressions

// verilog_format: off
`define stop $stop
`define checks(gotv,expv) do if ((gotv) != (expv)) begin $write("%%Error: %s:%0d:  got='%s' exp='%s'\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

module t;
  typedef string str2_t[2];

  function automatic string p(string v);
    return $sformatf("%p", v);
  endfunction

  localparam str2_t PARAM = '{"p\"q", "r\\s"};
  localparam string PARAM_TEXT = $sformatf("%p", PARAM);
  initial `checks(PARAM_TEXT, "'{\"p\\\"q\", \"r\\\\s\"}");
  localparam string PARAM_S_TEXT = $sformatf("%s", PARAM);
  initial `checks(PARAM_S_TEXT, PARAM_TEXT);
  localparam str2_t PERCENT = '{"q%q", "%%"};
  localparam string PERCENT_TEXT = $sformatf("%p", PERCENT);
  initial `checks(PERCENT_TEXT, "'{\"q%q\", \"%%\"}");

  typedef struct {
    string m;
    int k;
  } sm_t;
  function automatic string struct_text(string v);
    sm_t sm;
    sm.m = v;
    sm.k = 4;
    return $sformatf("%p", sm);
  endfunction
  localparam string STRUCT_TEXT = struct_text("sc");
  initial `checks(STRUCT_TEXT, "'{m:\"sc\", k:'h4}");

  initial begin
    for (int n = 0; n < 3; ++n) begin
      string base;
      base = $sformatf("v%0d", n);
      begin
        string fixed[2];
        string s;
        string exp;
        fixed = '{base, {base, "\"\n"}};
        exp = {"'{", p(fixed[0]), ", ", p(fixed[1]), "}"};
        s = $sformatf("%p", fixed);
        `checks(s, exp);
        s = $sformatf("%0p", fixed);
        `checks(s, exp);
        s = $sformatf("%p %p", fixed, base);
        `checks(s, {exp, " ", p(base)});
        s = $sformatf("%s|%d|%5s", fixed, fixed, fixed);
        `checks(s, {exp, "|", exp, "|", exp});
        $swrite(s, fixed);
        `checks(s, exp);
        if (n == 0) $display("%p", fixed);
      end
      begin
        string nonzero[1:3];
        string s;
        foreach (nonzero[i]) nonzero[i] = $sformatf("%s%0d", base, i);
        s = $sformatf("%p", nonzero);
        `checks(s, {"'{", p(nonzero[1]), ", ", p(nonzero[2]), ", ", p(nonzero[3]), "}"});
        $sformat(s, "%p", nonzero);
        `checks(s, {"'{", p(nonzero[1]), ", ", p(nonzero[2]), ", ", p(nonzero[3]), "}"});
      end
      begin
        string two[2][3];
        string s;
        foreach (two[i, j]) two[i][j] = $sformatf("%s_%0d%0d", base, i, j);
        s = $sformatf("%p", two);
        `checks(s, {"'{'{", p(two[0][0]), ", ", p(two[0][1]), ", ", p(two[0][2]), "}, '{",
                    p(two[1][0]), ", ", p(two[1][1]), ", ", p(two[1][2]), "}}"});
      end
      begin
        string three[2][1][2];
        string s;
        foreach (three[i, j, k]) three[i][j][k] = $sformatf("%0d%0d%0d", i, j, k + n);
        s = $sformatf("%p", three);
        `checks(s, {"'{'{'{", p(three[0][0][0]), ", ", p(three[0][0][1]), "}}, '{'{",
                    p(three[1][0][0]), ", ", p(three[1][0][1]), "}}}"});
        if (n == 0) $display("%p", three);
      end
      begin
        str2_t typed;
        string s;
        typed = '{"", base};
        s = $sformatf("%p", typed);
        `checks(s, {"'{\"\", ", p(base), "}"});
        if (n == 0) $write("%p\n", typed);
      end
      begin
        typedef struct {
          string a[2];
          int i;
        } sa_t;
        sa_t holder;
        sa_t holders[2];
        string s;
        holder.a = '{base, "h"};
        holder.i = n;
        holders = '{holder, '{'{"g", base}, n + 1}};
        s = $sformatf("%p", holder);
        `checks(s, {"'{a:'{", p(base), ", \"h\"}, i:'h", $sformatf("%0h", n), "}"});
        s = $sformatf("%p", holders);
        `checks(s, {"'{'{a:'{", p(base), ", \"h\"}, i:'h", $sformatf("%0h", n), "}, '{a:'{\"g\", ",
                    p(base), "}, i:'h", $sformatf("%0h", n + 1), "}}"});
      end
      begin
        string dyn[];
        string q[$];
        string assoc[int];
        string s;
        dyn = '{base, "d"};
        q = '{"q", base};
        assoc[2] = base;
        s = $sformatf("%p", dyn);
        `checks(s, {"'{", p(base), ", \"d\"}"});
        s = $sformatf("%p", q);
        `checks(s, {"'{\"q\", ", p(base), "}"});
        s = $sformatf("%p", assoc);
        `checks(s, {"'{'h2:", p(base), "}"});
      end
      begin
        string s;
        s = $sformatf("%p", base);
        `checks(s, {"\"", base, "\""});
        $swrite(s, base);
        `checks(s, base);
      end
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

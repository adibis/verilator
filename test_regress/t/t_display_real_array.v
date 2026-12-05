// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// A real unpacked array prints as an aggregate of reals under every format letter
// (IEEE 1800-2023 21.2.1.7 for %p), and the arguments after it keep their values

// verilog_format: off
`define stop $stop
`define checks(gotv,expv) do if ((gotv) != (expv)) begin $write("%%Error: %s:%0d:  got='%s' exp='%s'\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

module t;
  typedef real real2_t[2];

  function automatic string p(real r);
    return $sformatf("%p", r);
  endfunction

  localparam real2_t PARAM = '{1.25, -0.5};
  localparam string PARAM_TEXT = $sformatf("%p", PARAM);
  initial `checks(PARAM_TEXT, "'{1.25, -0.5}");

  task automatic args_after_array();
    real a[2];
    real b[1];
    real m[2][1];
    string s;
    string tail;
    int i1;
    int fd;

    a = '{1.5, -2.25};
    b = '{3.25};
    m = '{'{0.5}, '{-8.0}};
    i1 = $urandom_range(12345, 12345);
    tail = $sformatf("tail%0d", i1);
    s = $sformatf("%s|%0s|%5s|%c|%u|%z|%v|%h|%d|%0d", a, a, a, a, a, a, a, a, a, a);
    `checks(s, {"'{1.5, -2.25}|'{1.5, -2.25}|'{1.5, -2.25}|'{1.5, -2.25}|'{1.5, -2.25}|",
                "'{1.5, -2.25}|'{1.5, -2.25}|'{1.5, -2.25}|'{1.5, -2.25}|'{1.5, -2.25}"});
    s = $sformatf("[%s] [%0d] [%s] [%0d] [%s]", a, i1, tail, i1, tail);
    `checks(s, "['{1.5, -2.25}] [12345] [tail12345] [12345] [tail12345]");
    s = $sformatf("%s %s %0d %s", b, m, i1, tail);
    `checks(s, "'{3.25} '{'{0.5}, '{-8}} 12345 tail12345");
    $display(a);
    $display("[", a, "] ", i1, " ", tail);
    $display("[%s] [%0d] [%s]", a, i1, tail);
    $write("[%d|%s]\n", b, tail);
    fd = $fopen("/dev/null", "w");
    $fdisplay(fd, "[%s] [%0d] [%s]", a, i1, tail);
    $fclose(fd);
  endtask

  initial begin
    for (int n = 0; n < 3; ++n) begin
      real base;
      base = 1.5 * n - 2.25;
      begin
        real fixed[3];
        string s;
        string exp;
        foreach (fixed[i]) fixed[i] = base + i;
        exp = {"'{", p(fixed[0]), ", ", p(fixed[1]), ", ", p(fixed[2]), "}"};
        s = $sformatf("%p", fixed);
        `checks(s, exp);
        s = $sformatf("%0p", fixed);
        `checks(s, exp);
        s = $sformatf("%d", fixed);
        `checks(s, exp);
        s = $sformatf("%p %p", fixed, base);
        `checks(s, {exp, " ", p(base)});
        $swrite(s, fixed);
        `checks(s, exp);
        if (n == 0) begin
          $display("%p", fixed);
          $display(fixed);
          $display("%d", fixed);
        end
      end
      begin
        real nonzero[1:3];
        string s;
        foreach (nonzero[i]) nonzero[i] = base * i;
        $sformat(s, "%p", nonzero);
        `checks(s, {"'{", p(nonzero[1]), ", ", p(nonzero[2]), ", ", p(nonzero[3]), "}"});
      end
      begin
        real two[2][3];
        string s;
        foreach (two[i, j]) two[i][j] = base + 10 * i + j;
        s = $sformatf("%p", two);
        `checks(s, {"'{'{", p(two[0][0]), ", ", p(two[0][1]), ", ", p(two[0][2]), "}, '{",
                    p(two[1][0]), ", ", p(two[1][1]), ", ", p(two[1][2]), "}}"});
        if (n == 0) $display("%p", two);
      end
      begin
        shortreal short[2];
        realtime times[2];
        string s;
        short = '{base, 2 * base};
        times = '{base + 0.5, base - 0.5};
        s = $sformatf("%p", short);
        `checks(s, {"'{", p(short[0]), ", ", p(short[1]), "}"});
        s = $sformatf("%p", times);
        `checks(s, {"'{", p(times[0]), ", ", p(times[1]), "}"});
        if (n == 0) $write("%p\n", short);
      end
      begin
        real2_t typed;
        string s;
        string fmt;
        typed = '{base, 1e10};
        fmt = n[0] ? "%p" : "%0p";
        s = $sformatf(fmt, typed);
        `checks(s, {"'{", p(base), ", ", p(1e10), "}"});
      end
      begin
        typedef struct {real a[2];} ra_t;
        ra_t holder;
        ra_t holders[2];
        string s;
        holder.a = '{base, 3.5};
        holders = '{holder, '{'{-1.0, base}}};
        s = $sformatf("%p", holder);
        `checks(s, {"'{a:'{", p(base), ", ", p(3.5), "}}"});
        s = $sformatf("%p", holders);
        `checks(s, {"'{'{a:'{", p(base), ", ", p(3.5), "}}, '{a:'{", p(-1.0), ", ", p(base),
                    "}}}"});
      end
      begin
        real dyn[];
        real q[$];
        real assoc[int];
        string s;
        dyn = '{base, 0.125};
        q = '{base, -base};
        assoc[3] = base;
        assoc[1] = 0.75;
        s = $sformatf("%p", dyn);
        `checks(s, {"'{", p(base), ", ", p(0.125), "}"});
        s = $sformatf("%p", q);
        `checks(s, {"'{", p(base), ", ", p(-base), "}"});
        s = $sformatf("%p", assoc);
        `checks(s, {"'{'h1:", p(0.75), ", 'h3:", p(base), "}"});
      end
      begin
        typedef struct {
          real r;
          int i;
        } rs_t;
        rs_t structs[2];
        string s;
        structs = '{'{base, n}, '{-base, n + 1}};
        s = $sformatf("%p", structs);
        `checks(s, {"'{'{r:", p(base), ", i:'h", $sformatf("%0h", n), "}, '{r:", p(-base),
                    ", i:'h", $sformatf("%0h", n + 1), "}}"});
      end
    end
    args_after_array();
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

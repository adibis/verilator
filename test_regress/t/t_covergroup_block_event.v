// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// Block events sample a covergroup immediately before the first statement of a task or
// function, or immediately after its last statement, but not when it is disabled (IEEE
// 1800-2023 19.3)

module t;
  int v;

  // One begin and one end sample of each call: 0 then 1, and 1 then 2
  function automatic void set_v(int value);
    v = value;
  endfunction
  // verilog_format: off
  covergroup cg_begin @@(begin set_v);
  // verilog_format: on
    cp: coverpoint v {
      bins b[] = {[0 : 3]};
    }
  endgroup
  // verilog_format: off
  covergroup cg_end @@(end set_v);
  // verilog_format: on
    cp: coverpoint v {
      bins b[] = {[0 : 3]};
    }
  endgroup
  cg_begin c_begin = new;
  cg_end c_end = new;
  // An instance held by two variables, and a variable holding none
  cg_end c_alias;
  cg_end c_none;
  // No variable of this type
  // verilog_format: off
  covergroup cg_unused @@(begin set_v);
  // verilog_format: on
    cp: coverpoint v;
  endgroup
  initial begin
    c_alias = c_end;
    set_v(1);
    set_v(2);
  end

  // The end of a task is after its delay
  int w;
  task automatic set_w_later(int value);
    #5;
    w = value;
  endtask
  // verilog_format: off
  covergroup cg_delay @@(begin set_w_later or end set_w_later);
  // verilog_format: on
    cp: coverpoint w {
      bins b[] = {[0 : 7]};
    }
  endgroup
  cg_delay c_delay = new;
  initial begin
    #10;
    set_w_later(7);
  end

  // Each call of a recursive function, ended by a return: begin samples 0 to 3, then the four
  // ends 4
  int calls;
  function automatic int countdown(int n);
    calls = calls + 1;
    if (n == 0) return 0;
    return countdown(n - 1);
  endfunction
  // verilog_format: off
  covergroup cg_recursion @@(begin countdown or end countdown);
  // verilog_format: on
    cp: coverpoint calls {
      bins b[] = {[0 : 7]};
    }
  endgroup
  cg_recursion c_recursion = new;
  initial begin
    #20;
    void'(countdown(3));
  end

  // A function also called in a constant expression samples only when called at run time
  function automatic int twice(int x);
    return 2 * x;
  endfunction
  localparam int TWICE = twice(3);
  int u = TWICE;
  // verilog_format: off
  covergroup cg_constant @@(end twice);
  // verilog_format: on
    cp: coverpoint u {
      bins b[] = {[0 : 7]};
    }
  endgroup
  cg_constant c_constant = new;
  initial begin
    #30;
    u = twice(2);
  end

  // Disabled, a task does not end: one end sample, 2
  int d;
  task automatic set_d(int value);
    d = value;
    if (value == 3) disable set_d;
    d = value + 1;
  endtask
  // verilog_format: off
  covergroup cg_disable @@(end set_d);
  // verilog_format: on
    cp: coverpoint d {
      bins b[] = {[0 : 7]};
    }
  endgroup
  cg_disable c_disable = new;
  initial begin
    #40;
    set_d(1);
    set_d(3);
  end

  // An embedded covergroup's block event is of a method of its class
  class Counter;
    int count;
    // verilog_format: off
    covergroup cg_embedded @@(end bump);
    // verilog_format: on
      cp: coverpoint count {
        bins b[] = {[0 : 3]};
      }
    endgroup
    function new();
      cg_embedded = new;
    endfunction
    function void bump();
      count = count + 1;
    endfunction
  endclass
  initial begin
    Counter counter;
    #50;
    counter = new;
    counter.bump();
    counter.bump();
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2025 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

module t;

  class A;
    int num;
    function new(int num);
      this.num = num;
    endfunction
  endclass

  class B;
    static A obj = new(2);
  endclass

  class C;
    static A obj = new(5);
  endclass

  initial begin
    #1;
    $display("Bobj=%p Cobj=%p eq=%p", B::obj, C::obj, (B::obj == C::obj));
    if (B::obj == C::obj) $stop;
    $write("*-* All Finished *-*\n");
    $finish;
  end

  class Base;
    int k = 5;
    int arr[3] = '{1, 2, 3};
  endclass

  class Derived extends Base;
    int k = 50;
    int arr[3] = '{10, 20, 30};
    function void check();
      int diff;
      diff = k - super.k;
      `checkd(diff, 45);
      `checkd(k != super.k, 1'b1);
      `checkd(arr[1] - super.arr[1], 18);
      k = super.k;
      `checkd(k, 5);
    endfunction
  endclass

  class Leaf extends Derived;
    int k = 500;
    function void check_leaf();
      Base b = this;
      `checkd(k - super.k, 450);
      `checkd(super.k - b.k, 45);
    endfunction
  endclass

  // Same-named members of a base and derived class are different variables
  initial begin
    automatic Derived d = new;
    automatic Leaf l = new;
    d.check();
    l.check_leaf();
  end

  task tk1;
    int x;
    x = 5;
  endtask
  task tk2;
    int x;
    x = 50;
  endtask
  function automatic int task_local_diff();
    int x = 500;
    return (x - tk1.x) * 1000 + (tk1.x - x);
  endfunction

  // Same-named locals of different tasks are different variables
  initial begin
    tk1();
    tk2();
    `checkd(tk2.x - tk1.x, 45);
    `checkd(task_local_diff(), 494505);
  end

endmodule

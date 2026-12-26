// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2023 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

module t;

  int qdel[$];
  int qkept[$];

  task automatic func(ref int vrefed);
`ifdef TEST_NOINLINE
    // verilator no_inline_task
`endif
    `checkd(vrefed, 2);
    #100;
    vrefed = 10;
    #10;
    `checkd(vrefed, 10);
  endtask

  initial begin
    qkept.push_back(1);
    qkept.push_back(2);
    qkept.push_back(3);
    qdel = qkept;
    $display("qkept=%p  qdel=%p", qkept, qdel);
    `checkd(qkept[0], 1);
    `checkd(qkept[1], 2);
    `checkd(qkept[2], 3);

    func(qdel[1]);
    func(qkept[1]);

    $display("qkept=%p  qdel=%p", qkept, qdel);
    `checkd(qdel.size, 0);
    `checkd(qkept[0], 1);
    `checkd(qkept[1], 10);
    `checkd(qkept[2], 3);
  end

  initial begin
    #50;
    `checkd(qdel[1], 2);
    `checkd(qkept[1], 2);
    qdel.delete();
    #100;

    $write("*-* All Finished *-*\n");
    $finish;
  end

  class Cls;
    int x;
  endclass

  // A ref argument to a member keeps the object alive while the task waits, after the last
  // handle to it is gone
  initial begin
    Cls h;
    Cls fresh[4];
    h = new;
    h.x = 2;
    fork
      func(h.x);
    join_none
    #50;
    h = null;
    #1;
    foreach (fresh[i]) fresh[i] = new;
    #69;
    foreach (fresh[i]) `checkd(fresh[i].x, 0);
  end

  class Kept;
    static Kept kept[$];
    static Kept only;
    int x;
    function void keep();
      only = null;
      kept.push_back(this);
    endfunction
  endclass

  // An object that its method references again, after the last handle to it is gone, stays alive
  initial begin
    Kept fresh[4];
    Kept::only = new;
    Kept::only.x = 3;
    Kept::only.keep();
    #1;
    foreach (fresh[i]) fresh[i] = new;
    `checkd(Kept::kept[0].x, 3);
  end

endmodule

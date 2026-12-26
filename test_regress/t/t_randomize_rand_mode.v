// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2023 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkh(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got='h%x exp='h%x\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class Base;
  rand int m_one;

  task test1;
    m_one.rand_mode(0);
    `checkh(m_one.rand_mode(), 0);
    verify(0);

    m_one.rand_mode(1);
    `checkh(m_one.rand_mode(), 1);
    verify(1);
  endtask

  task verify(int mode_one);
    bit one_ne10 = '0;
    int v;
    if (m_one.rand_mode() != mode_one) $stop;
    for (int i = 0; i < 20; ++i) begin
      m_one = 10;
      v = randomize();
      if (m_one != 10) one_ne10 = 1'b1;
`ifdef TEST_VERBOSE
      $display("one=%0d(rand_mode=%0d)", m_one, mode_one);
`endif
    end
    if (mode_one != 0 && !one_ne10) $stop;
    if (mode_one == 0 && one_ne10) $stop;
  endtask

endclass

class Ctl;
  function bit off();
    return 1'b0;
  endfunction
endclass

class Packet extends Base;
  rand int m_two;

  function bit off();
    return 1'b0;
  endfunction

  static function bit on();
    return 1'b1;
  endfunction

  task test2;
    rand_mode(0);
    `checkh(m_one.rand_mode(), 0);
    `checkh(m_two.rand_mode(), 0);
    verify(0, 0);

    m_one.rand_mode(0);
    `checkh(m_one.rand_mode(), 0);
    m_two.rand_mode(1);
    `checkh(m_two.rand_mode(), 1);
    verify(0, 1);
  endtask

  task test3;
    Ctl ctl = new;
    this.rand_mode(off());
    verify(0, 0);
    rand_mode(on());
    verify(1, 1);
    rand_mode(ctl.off());
    verify(0, 0);
  endtask

  task verify(int mode_one, int mode_two);
    bit one_ne10 = '0;
    bit two_ne10 = '0;
    int v;
    if (m_one.rand_mode() != mode_one) $stop;
    if (m_two.rand_mode() != mode_two) $stop;
    for (int i = 0; i < 20; ++i) begin
      m_one = 10;
      m_two = 10;
      v = randomize();
      if (m_one != 10) one_ne10 = 1'b1;
      if (m_two != 10) two_ne10 = 1'b1;
`ifdef TEST_VERBOSE
      $display("one=%0d(rand_mode=%0d) two=%0d(rand_mode=%0d)", m_one, mode_one, m_two, mode_two);
`endif
    end
    if (mode_one != 0 && !one_ne10) $stop;
    if (mode_two != 0 && !two_ne10) $stop;
    if (mode_one == 0 && one_ne10) $stop;
    if (mode_two == 0 && two_ne10) $stop;
  endtask

endclass

// rand_mode() without an object, whose on_off argument is a bit
class ModeArg;
  rand int m;
  function void set_mode(int v);
    rand_mode(v);
  endfunction
  function void set_mode_real(real v);
    rand_mode(v);
  endfunction
endclass

module t;

  Packet p;

  int v;

  initial begin
    p = new;

    p.test1();
    p.test2();
    p.test3();

    // IEEE: function void object[.random_variable].rand_mode(bit on_off);
    // IEEE: function int object.random_variable.rand_mode();
    // Not legal to get current rand() value on a class-only call

    // We call rand_mode here too becuase the parsing is different from that
    // called from the class itself
    p.m_one.rand_mode(0);
    `checkh(p.m_one.rand_mode(), 0);
    p.m_two.rand_mode(0);
    `checkh(p.m_two.rand_mode(), 0);
    p.verify(0, 0);

    p.m_one.rand_mode(0);
    `checkh(p.m_one.rand_mode(), 0);
    p.m_two.rand_mode(1);
    `checkh(p.m_two.rand_mode(), 1);
    p.verify(0, 1);

    p.rand_mode(1);
    p.verify(1, 1);

    p.rand_mode(0);
    p.verify(0, 0);

    begin
      // Indices in the receiver are only read
      Packet pa[2];
      int idxu[2];
      int idxa[string];
      int idxw[*];
      int idxd[];
      int idxq[$];
      pa[0] = new;
      pa[idxu[1]].m_one.rand_mode(0);
      pa[idxa["k"]].m_one.rand_mode(0);
      pa[idxw["k"]].m_one.rand_mode(0);
      pa[idxd[0]].m_one.rand_mode(0);
      pa[idxq[0]].m_one.rand_mode(0);
      `checkh(pa[0].m_one.rand_mode(), 0);
      `checkh(idxa.size(), 0);
      `checkh(idxw.size(), 0);
      `checkh(idxd.size(), 0);
      `checkh(idxq.size(), 0);
    end

    begin
      // An integral value gives its least significant bit, and a real value is rounded first
      automatic ModeArg ma = new;
      ma.set_mode(2);
      `checkh(ma.m.rand_mode(), 0);
      ma.set_mode(3);
      `checkh(ma.m.rand_mode(), 1);
      ma.set_mode_real(0.25);
      `checkh(ma.m.rand_mode(), 0);
      ma.set_mode_real(0.75);
      `checkh(ma.m.rand_mode(), 1);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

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

  function void all_off();
    this.rand_mode(0);
  endfunction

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

class Packet extends Base;
  rand int m_two;

  task freeze_other(Packet o);
    o.m_two.rand_mode(0);
    o.rand_mode(0);
  endtask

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

class Derived extends Packet;
  rand bit [6:0] m_three;
  rand struct packed {
    bit [2:0] f;
    bit [4:0] g;
  } m_packed;
  static rand bit [6:0] m_static;
endclass

class ParamDerived #(
    int W = 3
) extends Base;
  rand bit [W-1:0] m_w;
endclass

module t;

  initial begin : other_object
    automatic Packet a = new;
    automatic Packet b = new;
    a.freeze_other(b);
    `checkh(b.m_one.rand_mode(), 0);
    `checkh(b.m_two.rand_mode(), 0);
    `checkh(a.m_one.rand_mode(), 1);
    `checkh(a.m_two.rand_mode(), 1);
  end

  Packet p;

  int v;

  initial begin
    p = new;

    p.test1();
    p.test2();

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
      Packet q;
      int r;
      p.m_one.rand_mode(1);
      r = (p.m_one.rand_mode() == 1) ? 11 : 22;
      `checkh(r, 11);
      p.m_one.rand_mode(0);
      r = (p.m_one.rand_mode() == 1) ? 11 : 22;
      `checkh(r, 22);
      q = p;
      q.m_one.rand_mode(1);
      r = (p.m_one.rand_mode() == 1) ? 11 : 22;
      `checkh(r, 11);
    end

    begin
      // Object rand_mode() through a base class handle sets the members of the derived class
      Derived d;
      Base b;
      Base bs[2];
      ParamDerived #(5) pd;
      int changed;
      d = new;
      b = d;
      b.rand_mode(0);
      `checkh(d.m_packed.rand_mode(), 0);
      d.m_three = 7'd10;
      d.m_packed = 8'h5a;
      Derived::m_static = 7'd9;
      for (int i = 0; i < 20; ++i) begin
        v = b.randomize();
        `checkh(v, 1);
        `checkh(d.m_three, 7'd10);
        `checkh(d.m_packed, 8'h5a);
        `checkh(Derived::m_static, 7'd9);
      end
      b.rand_mode(1);
      `checkh(d.m_packed.rand_mode(), 1);
      changed = 0;
      for (int i = 0; i < 20; ++i) begin
        v = d.randomize();
        `checkh(v, 1);
        if (d.m_three != 7'd10 && d.m_packed != 8'h5a && Derived::m_static != 7'd9) ++changed;
      end
      `checkh(changed > 0, 1);
      d.all_off();
      d.m_three = 7'd11;
      v = d.randomize();
      `checkh(d.m_three, 7'd11);
      b.rand_mode(1);
      bs[0] = d;
      bs[1] = new;
      foreach (bs[i]) begin
        automatic Base e = bs[i];
        e.rand_mode(0);
      end
      v = d.randomize();
      `checkh(d.m_three, 7'd11);
      pd = new;
      b = pd;
      b.rand_mode(0);
      pd.m_w = 5'd17;
      for (int i = 0; i < 20; ++i) begin
        v = pd.randomize();
        `checkh(pd.m_w, 5'd17);
      end
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// Test embedded covergroup inheritance, 'covergroup extends' (IEEE 1800-2023 19.4.1)

// verilog_format: off
`define stop $stop
`define checkr(gotv,expv) do if ((gotv) > (expv) + 1e-9 || (gotv) < (expv) - 1e-9) begin $write("%%Error: %s:%0d:  got=%f exp=%f\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

// A derived covergroup overriding an option and adding a coverpoint
class repro_base;
  bit [1:0] a;
  covergroup g1;
    option.weight = 10;
    ca: coverpoint a;
  endgroup
  function new();
    g1 = new;
  endfunction
endclass
class repro_derived extends repro_base;
  bit d;
  covergroup extends g1;
    option.weight = 1;
    cd: coverpoint d;
  endgroup
  function new();
    super.new();
  endfunction
endclass

// The example of 19.4.1: a covergroup with arguments, and its derived covergroup
class base;
  enum {red, green, blue} color;
  covergroup g1(bit [3:0] a) with function sample (bit b);
    option.weight = 10;
    option.per_instance = 1;
    coverpoint a;
    coverpoint b;
    c: coverpoint color;
  endgroup
  function new();
    g1 = new(4);
  endfunction
endclass

class derived extends base;
  bit d;
  covergroup extends g1;
    option.weight = 1;  // Overrides the weight from base g1
    c: coverpoint color {  // Overrides the c coverpoint in base g1
      ignore_bins ignore = {blue};
    }
    coverpoint d;  // Adds a coverpoint
    cross a, d;  // Crosses the added coverpoint with an inherited one
  endgroup : g1
  function new();
    super.new();
  endfunction
endclass

// A derived covergroup of a derived covergroup, of a class not directly extending the base
class derived1 extends derived;
endclass
class derived2 extends derived1;
  bit [1:0] e;
  covergroup extends g1;
    coverpoint e;
  endgroup
endclass

// A covergroup without arguments, whose derived covergroup is sampled at its coverage event
class clocked;
  event ev;
  bit [1:0] v;
  covergroup g2 @(ev);
    cv: coverpoint v;
  endgroup
  function new();
    this.g2 = new;
  endfunction
endclass
class clocked_derived extends clocked;
  bit w;
  covergroup extends g2;
    cw: coverpoint w;
  endgroup
endclass

// Unlabeled coverpoints of a base and of its derived covergroup, both kept
class unlabeled;
  bit [1:0] u;
  covergroup g3;
    coverpoint u + 2'd1;
  endgroup
  function new();
    g3 = new;
  endfunction
endclass
class unlabeled_derived extends unlabeled;
  covergroup extends g3;
    coverpoint u[0];
  endgroup
endclass

// A reference argument of the base covergroup, read when sampled
class with_ref;
  int val;
  covergroup g4(ref int x);
    cx: coverpoint x {
      bins hi = {[2 : 3]};
    }
  endgroup
  function new();
    g4 = new(val);
  endfunction
endclass
class with_ref_derived extends with_ref;
  bit w;
  covergroup extends g4;
    cw: coverpoint w;
  endgroup
endclass

module t;
  initial begin
    automatic repro_derived rp = new;
    automatic base b = new;
    automatic derived o = new;
    automatic derived2 o2 = new;
    automatic base h = o;
    automatic clocked c0 = new;
    automatic clocked_derived cd = new;
    automatic clocked ch = cd;

    // ca, cd
    rp.a = 1;
    rp.d = 1;
    rp.g1.sample();
    `checkr(rp.g1.get_inst_coverage(), 100.0 * (0.25 + 0.5) / 2);
    `checkd(rp.g1.option.weight, 1);

    // a, b, c
    b.color = base::red;
    b.g1.sample(1);
    b.color = base::green;
    b.g1.sample(0);
    b.color = base::blue;
    b.g1.sample(0);
    `checkr(b.g1.get_inst_coverage(), 100.0 * (1.0 / 16 + 1.0 + 1.0) / 3);
    `checkd(b.g1.option.weight, 10);

    // Through the base's handle: a, b, c without blue, d, a x d
    o.color = base::green;
    o.d = 1;
    h.g1.sample(0);
    `checkr(o.g1.get_inst_coverage(), 100.0 * (1.0 / 16 + 0.5 + 0.5 + 0.5 + 1.0 / 32) / 5);
    `checkr(h.g1.get_inst_coverage(), 100.0 * (1.0 / 16 + 0.5 + 0.5 + 0.5 + 1.0 / 32) / 5);
    `checkd(o.g1.option.weight, 1);
    // Separate types (19.4.1)
    `checkr(b.g1.get_coverage(), 100.0 * (1.0 / 16 + 1.0 + 1.0) / 3);
    `checkr(h.g1.get_coverage(), 100.0 * (1.0 / 16 + 0.5 + 0.5 + 0.5 + 1.0 / 32) / 5);

    // a, b, c without blue, d, a x d, e
    o2.color = base::blue;
    o2.e = 2;
    o2.g1.sample(1);
    `checkr(o2.g1.get_inst_coverage(), 100.0 * (1.0 / 16 + 0.5 + 0.5 + 1.0 / 32 + 0.25) / 6);
    `checkd(o2.g1.option.weight, 1);

    // cv; cv, cw
    c0.v = 1;
    cd.v = 2;
    cd.w = 1;
    ->c0.ev;
    ->ch.ev;
    #1;
    `checkr(c0.g2.get_inst_coverage(), 25.0);
    `checkr(cd.g2.get_inst_coverage(), 37.5);

    // cx at the value when sampled, cw
    begin
      automatic with_ref_derived rd = new;
      rd.val = 3;
      rd.w = 1;
      rd.g4.sample();
      `checkr(rd.g4.get_inst_coverage(), 100.0 * (1.0 + 0.5) / 2);
    end

    // u + 1, u[0]
    begin
      automatic unlabeled_derived ud = new;
      ud.u = 2;
      ud.g3.sample();
      `checkr(ud.g3.get_inst_coverage(), 100.0 * (0.25 + 0.5) / 2);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

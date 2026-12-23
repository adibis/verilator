// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2024 Antmicro Ltd
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

`define check_rand(cl, field, cond) \
begin \
  automatic longint prev_result; \
  automatic int ok; \
  if (!bit'(cl.randomize())) $stop; \
  prev_result = longint'(field); \
  if (!(cond)) $stop; \
  repeat(9) begin \
    longint result; \
    if (!bit'(cl.randomize())) $stop; \
    result = longint'(field); \
    if (!(cond)) $stop; \
    if (result != prev_result) ok = 1; \
    prev_result = result; \
  end \
  if (ok != 1) $stop; \
end

class Foo;
  rand int q[$];
  rand int q2[$][$];
  int x = 1;
  constraint c {
    q.size() == 15;
    q2.size() == 10;
  }
endclass

class Bar;
  rand int q[$];
  rand int min_size;
  rand int q2[$];
  constraint c {
    min_size > 2;
    q.size() >= min_size;
    q.size() < 10;
  };
  constraint c2 {
    q2.size() < 7;
  }
endclass

class Baz;
  rand Foo foo_arr[];
  constraint c_foo {
    foo_arr.size == 7;
  }
endclass

class Item;
endclass

class Kept;
  rand bit [6:0] q[$];
  rand int d[];
  rand Item h[$];
  int st;
  constraint c_size {
    q.size() inside {[4 : 5]};
    d.size() == 6;
    h.size() == 1;
  }
  constraint c_state {st inside {[1 : 4]};}
endclass

module t;
  initial begin
    automatic Foo foo = new;
    automatic Bar bar = new;
    automatic Baz baz = new;

    void'(foo.randomize());
    if (foo.q.size() != 15) $stop;
    if (foo.q2.size() != 10) $stop;

    `check_rand(bar, bar.q.size(), bar.q.size() > 2 && bar.q.size() < 10);
    `check_rand(bar, bar.q2.size(), bar.q2.size() < 7);

    baz.foo_arr = new[4];
    for (int i = 0; i < 4; i++) baz.foo_arr[i] = new;
    baz.foo_arr[2].x = 2;
    void'(baz.randomize());

    if (baz.foo_arr.size() != 7) $stop;
    for (int i = 0; i < 4; i++) if (baz.foo_arr[i] == null) $stop;
    for (int i = 4; i < 7; i++) if (baz.foo_arr[i] != null) $stop;
    if (baz.foo_arr[2].x != 2) $stop;
    `check_rand(baz, baz.foo_arr[1].q[5], 1'b1);

    // A failed randomize() keeps the array sizes (IEEE 1800-2023 18.6.3)
    begin
      automatic Kept kept = new;
      automatic Item item0 = new;
      automatic Item item1 = new;
      int ok;
      kept.st = 9;
      kept.q = '{1, 2, 3};
      kept.d = new[3];
      kept.h = '{item0, item1};
      ok = kept.randomize();
      `checkd(ok, 0);
      `checkd(kept.q.size(), 3);
      `checkd(kept.d.size(), 3);
      `checkd(kept.h.size(), 2);
      `checkd(kept.h[0] == item0 && kept.h[1] == item1, 1'b1);
      kept.st = 2;
      ok = kept.randomize();
      `checkd(ok, 1);
      `checkd(kept.q.size() inside {[4 : 5]}, 1'b1);
      `checkd(kept.d.size(), 6);
      `checkd(kept.h.size(), 1);
      kept.st = 9;
      kept.q = '{1, 2};
      ok = kept.randomize();
      `checkd(ok, 0);
      `checkd(kept.q.size(), 2);
      `checkd(kept.d.size(), 6);
      `checkd(kept.h.size(), 1);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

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

class Bounded #(int N = 2);
  rand bit [4:0] bq[$:3];
  rand bit [4:0] pq[$:N * 2 + 1];
  bit en;
  constraint c_size {
    bq.size() inside {[2:9]};
    pq.size() > 5;
    en -> bq.size() == 6;
  }
endclass

class BoundedInline;
  rand bit [4:0] bq[$:3];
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

    // A bounded queue is never sized past its bound (IEEE 1800-2023 7.10.5)
    begin
      automatic Bounded#() b = new;
      automatic BoundedInline bi = new;
      int ok;
      int size;
      int seen[int];
      repeat (20) begin
        ok = b.randomize();
        `checkd(ok, 1);
        `checkd(b.bq.size() inside {[2:4]}, 1'b1);
        `checkd(b.pq.size(), 6);
        seen[b.bq.size()] = 1;
      end
      `checkd(seen.num(), 3);
      b.en = 1;
      size = b.bq.size();
      ok = b.randomize();
      `checkd(ok, 0);
      `checkd(b.bq.size(), size);
      seen.delete();
      repeat (30) begin
        ok = bi.randomize() with {bq.size() inside {[1:6]};};
        `checkd(ok, 1);
        `checkd(bi.bq.size() inside {[1:4]}, 1'b1);
        seen[bi.bq.size()] = 1;
      end
      `checkd(seen.num(), 4);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class Base;
  rand bit [7:0] x;
endclass

class Self extends Base;
  rand bit [6:0] data[3];
  rand Base h;
  rand bit [7:0] y;
  constraint c {
    y == h.x + 8'd1;
    h.x < 8'd100;
  }
endclass

class Sub extends Self;
  rand bit [7:0] z;
endclass

typedef class Gated;

// Breaks its owner's self handle on its third randomization
class Breaker;
  rand bit [7:0] w;
  Gated owner;
  int n;
  function void pre_randomize();
    if (++n == 3) owner.h = null;
  endfunction
endclass

typedef Breaker breaker_t;

class Gated extends Base;
  rand breaker_t ks[1];
  rand Base h;
  rand bit [7:0] y;
  constraint c {y == h.x + 8'd1;}
endclass

typedef struct {rand Base b;} pair_t;

class Holder extends Base;
  rand pair_t p;
  rand Base h;
  constraint c {h.x < 8'd100;}
endclass

typedef struct {
  Base b;
  bit [6:0] v;
} plain_t;

typedef Base base_t;

class Loner extends Base;
  rand plain_t q;
  rand base_t h;
  constraint c {h.x < 8'd100;}
endclass

class Anchor;
  rand bit [7:0] x;
  constraint c {x < 8'd50;}
endclass

// Clears its self handle on its third randomization
class Loose extends Anchor;
  rand Anchor h;
  int n;
  function void pre_randomize();
    if (++n == 3) h = null;
  endfunction
endclass

// Rand handles to other objects randomize them, and so do self handles that pre_randomize()
// clears. Then the plusarg's case randomizes an object whose rand handle refers to the object
// itself (IEEE 1800-2023 18.4, 18.5.8), which stops.
module t;
  initial begin
    automatic Self self = new;
    automatic Sub sub = new;
    self.h = new;
    repeat (4) begin
      `checkd(self.randomize(), 1);
      `checkd(self.y, self.h.x + 8'd1);
      `checkd(self.h.x < 8'd100, 1'b1);
    end
    begin
      automatic Self other = new;
      other.h = new;
      self.h = other;
      `checkd(self.randomize(), 1);
    end
    sub.h = new;
    `checkd(sub.randomize(), 1);
    begin
      automatic Gated gated = new;
      gated.ks[0] = new;
      gated.ks[0].owner = gated;
      gated.h = gated;
      `checkd(gated.randomize(), 1);
    end
    begin
      automatic Holder holder = new;
      holder.p.b = new;
      holder.h = new;
      `checkd(holder.randomize(), 1);
    end
    begin
      automatic Anchor anchor = new;
      automatic Loose loose = new;
      // pre_randomize() clears the self handle, so randomize() returns
      `checkd(anchor.randomize(), 1);
      loose.h = loose;
      `checkd(loose.randomize(), 1);
    end
    self.h = self;
    sub.h = sub;
    if ($test$plusargs("loner")) begin
      automatic Loner loner = new;
      loner.h = loner;
      void'(loner.randomize());
    end
    if ($test$plusargs("self")) void'(self.randomize());
    if ($test$plusargs("args")) void'(self.randomize(h));
    if ($test$plusargs("with")) void'(self.randomize() with {y > 8'd0;});
    if ($test$plusargs("sub")) void'(sub.randomize());
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

class Elem;
  rand int p;
  function int twice();
    return p * 2;
  endfunction
endclass

class Held;
  rand int sum;
  rand Elem elems[2];
  function new();
    elems[0] = new();
    elems[1] = new();
  endfunction
endclass

// The elements may be the object of the rand handle
class Aliased;
  rand int sum;
  rand Elem r;
  Elem elems[1];
  function new();
    r = new();
    elems[0] = r;
  endfunction
endclass

class Seq;
  function int run(Held h);
    return h.randomize() with {
      sum == elems.sum() with (item.p);
      sum == elems.sum(e) with (e.twice());
    };
  endfunction
  function int run_aliased(Aliased a);
    return a.randomize() with {sum == elems.sum() with (item.p);};
  endfunction
endclass

module t;
  initial begin
    automatic Seq s = new;
    automatic Held h = new;
    automatic Aliased a = new;
    if (s.run(h) != 1) $stop;
    if (s.run_aliased(a) != 1) $stop;
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

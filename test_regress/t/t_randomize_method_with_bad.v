// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2024 Antmicro Ltd
// SPDX-License-Identifier: CC0-1.0

class Foo;
  rand int unsigned v;
  rand int unsigned arr[2];
  int unsigned w;
endclass

class Bar;
  rand int unsigned v;
  function void pre_randomize();
  endfunction
endclass

class Baz;
  rand int unsigned v;
  function int unsigned in_mod_function();
    return 1;
  endfunction
endclass

class Qux extends Baz;
endclass

module t_randomize_method_with_bad();
  int unsigned tbl[8];
  int unsigned q[$];

  function automatic int unsigned in_mod_function();
    return 5;
  endfunction

  function automatic int unsigned in_mod_plus(int unsigned k);
    return k + 1;
  endfunction

  initial begin
    automatic Foo foo = new;
    automatic Bar bar = new;
    automatic Baz baz = new;
    automatic Qux qux = new;
    int res;
    res = foo.randomize() with { v < (v > 3 ? in_mod_function() : 9); };
    res = foo.randomize() with { v dist { 1 := in_mod_function(), 2 := 1 }; };
    res = foo.randomize() with { foreach (arr[i]) arr[i] < in_mod_function(); };
    res = foo.randomize() with { v < q.sum() with (item + in_mod_function()); };
    res = bar.randomize() with { v < in_mod_function(); };
    res = baz.randomize() with { v == local::tbl[in_mod_function()]; };
    res = qux.randomize() with { v == local::tbl[in_mod_function()]; };
    res = foo.randomize() with { v < in_mod_plus(w); };
  end
endmodule

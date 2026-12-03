// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2024 Antmicro
// SPDX-License-Identifier: CC0-1.0

class Foo;
  int x;
  int y;

  static function Foo get;
    Foo foo = new;
    return foo;
  endfunction
endclass

class Bar;
  Foo foos[2];
endclass

class Baz;
  Bar bar = new;
endclass

module sub;
  Foo foo = new;
endmodule

module t;
  sub u ();
  initial begin
    automatic Foo foo = Foo::get();
    automatic Foo foos[] = new[1];
    void'(foo.randomize(Foo::get().x));
    void'(foo.randomize(foos[0].x));
    void'(foos[0].randomize(x, y));
    void'(u.foo.randomize(x));
    void'(foo.randomize(null));
    begin
      automatic Bar bar = new;
      automatic Baz baz = new;
      void'(baz.randomize(bar.foos[0].x));
      void'(baz.bar.randomize(foos[1].x));
    end
  end
endmodule

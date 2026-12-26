// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2024 Antmicro
// SPDX-License-Identifier: CC0-1.0

class Foo;
  int x;

  static function Foo get;
    Foo foo = new;
    return foo;
  endfunction
endclass

module t;
  initial void'(Foo::get().randomize(x));

  // A member of an unpacked struct or of a virtual interface as the receiver
  typedef struct {Foo h;} holder_t;
  holder_if hif ();
  initial begin
    holder_t s;
    virtual holder_if vif;
    void'(s.h.randomize(x));
    void'(vif.h.randomize(x));
  end
endmodule

interface holder_if;
  Foo h;
endinterface

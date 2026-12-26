// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

class Item;
  rand int x;
  int p;
  function int get();
    return p;
  endfunction
  function void strobe_property();
    $strobe("%0d", p);
  endfunction
  function void strobe_method();
    $strobe("%0d", get());
  endfunction
  function void strobe_this();
    $strobe("%0d", this == null);
  endfunction
  function void strobe_randomize();
    $strobe("%0d", randomize(x));
  endfunction
  function void monitor_property();
    $monitor("%0d", p);
  endfunction
endclass

class Holder;
  Item h;
  function void strobe_handle();
    $strobe("%0d", h.randomize(x));
  endfunction
endclass

module t;
  initial begin
    automatic Item it = new;
    automatic Holder hd = new;
    hd.h = it;
    it.strobe_property();
    it.strobe_method();
    it.strobe_this();
    it.strobe_randomize();
    it.monitor_property();
    hd.strobe_handle();
  end
endmodule

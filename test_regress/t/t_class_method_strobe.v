// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// $strobe and $monitor in class methods display at the end of the time step (IEEE 1800-2023
// 21.2.2, 21.2.3)

class Strober;
  static int s = 1;
  function void stb_static();
    $strobe("[%0t] STATIC s=%0d", $time, s);
  endfunction
  function void stb_local(int a);
    automatic int l = a * 2;
    $strobe("[%0t] LOCAL a=%0d l=%0d", $time, a, l);
  endfunction
  static function void stb_static_method();
    $strobe("[%0t] STATIC_METHOD s=%0d", $time, s);
  endfunction
endclass

class Derived extends Strober;
  static int ds = 7;
  function void stb_derived();
    $strobe("[%0t] DERIVED s=%0d ds=%0d", $time, s, ds);
  endfunction
endclass

class Param #(
    int W = 4
);
  static bit [W-1:0] ps = '1;
  function void stb();
    $strobe("[%0t] PARAM W=%0d ps=%0d", $time, W, ps);
  endfunction
endclass

class Mon;
  static int ms = 0;
  function void mon();
    $monitor("[%0t] MONITOR ms=%0d", $time, ms);
  endfunction
endclass

module t;
  initial begin
    automatic Strober st = new;
    automatic Derived d = new;
    automatic Param #(4) p4 = new;
    automatic Param #(9) p9 = new;
    automatic Mon m = new;
    // Static property changed after the call: the value at the end of the time step
    st.stb_static();
    Strober::s = 3;
    #1;
    for (int i = 1; i <= 3; ++i) begin
      st.stb_local(i);
      #1;
    end
    Strober::stb_static_method();
    #1;
    d.stb_derived();
    Derived::ds = 8;
    #1;
    p4.stb();
    p9.stb();
    #1;
    m.mon();
    #1;
    for (int i = 1; i <= 3; ++i) begin
      Mon::ms = i * 10;
      #1;
    end
    $monitoroff;
    #1;
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

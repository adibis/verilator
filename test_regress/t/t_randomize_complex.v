// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2025 Antmicro
// SPDX-License-Identifier: CC0-1.0

class SubClass;
  rand bit [2:0] field;
  function new();
    field = 0;
  endfunction
endclass
class MyClass;
  SubClass sc_inst2;
  function new();
    sc_inst2 = new;
  endfunction
endclass
;
class Deep;
  MyClass sc_inst1;
  function new();
    sc_inst1 = new;
  endfunction
endclass
;
class WeNeedToGoDeeper;
  Deep sc_inst;
  function new();
    sc_inst = new;
  endfunction
endclass
;

module t;
  typedef struct {SubClass h;} holder_t;
  holder_if hif ();

  initial begin
    automatic WeNeedToGoDeeper cl_inst = new;
    automatic MyClass cl_inst2 = new;
    repeat (10) begin
      if (cl_inst.sc_inst.sc_inst1.sc_inst2.randomize() with {field inside {1, 2, 3};} == 0) begin
        $stop;
      end
      if (cl_inst.sc_inst.sc_inst1.sc_inst2.field < 1 || cl_inst.sc_inst.sc_inst1.sc_inst2.field > 3) begin
        $stop;
      end
      if (cl_inst2.sc_inst2.randomize() with {field inside {1, 2, 3};} == 0) begin
        $stop;
      end
      if (cl_inst2.sc_inst2.field < 1 || cl_inst2.sc_inst2.field > 3) begin
        $stop;
      end
    end
    begin
      // A member of an unpacked struct or of a virtual interface as the receiver
      holder_t s;
      virtual holder_if vif;
      s.h = new;
      vif = hif;
      vif.h = new;
      repeat (10) begin
        if (s.h.randomize() with {field inside {4, 5};} == 0) $stop;
        if (s.h.field < 4 || s.h.field > 5) $stop;
        if (vif.h.randomize() with {field inside {6, 7};} == 0) $stop;
        if (vif.h.field < 6 || vif.h.field > 7) $stop;
      end
    end
    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

interface holder_if;
  SubClass h;
endinterface

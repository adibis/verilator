// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2009 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

module t;

  // Speced ignored: system calls.  I think this is nasty, so we error instead.

  // Speced Illegal: inout/output/ref not allowed
  localparam B1 = f_bad_output(1, 2);
  function integer f_bad_output(input [31:0] a, output [31:0] o);
    f_bad_output = 0;
  endfunction

  // Speced Illegal: void

  // Speced Illegal: dotted
  localparam EIGHT = 8;
  localparam B2 = f_bad_dotted(2);
  function integer f_bad_dotted(input [31:0] a);
    f_bad_dotted = t.EIGHT;
  endfunction

  // Speced Illegal: ref to non-local var
  integer modvar;
  localparam B3 = f_bad_nonparam(3);
  function integer f_bad_nonparam(input [31:0] a);
    f_bad_nonparam = modvar;
  endfunction

  // Speced Illegal: needs constant function itself

  // Our own - infinite loop
  localparam B4 = f_bad_infinite(3);
  function integer f_bad_infinite(input [31:0] a);
    while (1) begin
      f_bad_infinite = 0;
    end
  endfunction

  // Our own - stop
  localparam BSTOP = f_bad_stop(3);
  function integer f_bad_stop(input [31:0] a);
    $stop;
    return 0;
  endfunction

  // Verify $fatal works with sformatf as argument
  localparam BFATAL = f_bad_fatal(3);
  function integer f_bad_fatal(input [31:0] a);
    for (integer i = 0; i < 3; i++) begin
      $display("Printing in loop: %s", $sformatf("%0d", i));
    end
    $fatal(2, "%s", $sformatf("Fatal Error"));
    return 0;
  endfunction

  // Speced Illegal: ref to non-local var as an array index
  localparam integer TBL[3] = '{2, 5, 9};
  localparam B5 = f_bad_nonparam_index(3);
  function integer f_bad_nonparam_index(input [31:0] a);
    f_bad_nonparam_index = TBL[modvar];
  endfunction

  // Speced Illegal: ref to non-local var as an array index in an argument
  logic [1:0] modidx;
  localparam B6 = f_bad_index_arg(TBL[modidx]);
  localparam B7 = f_bad_index_args(TBL[modidx], 1);
  function integer f_bad_index_arg(input integer a);
    f_bad_index_arg = a;
  endfunction
  function integer f_bad_index_args(input integer a, input integer b);
    f_bad_index_args = a + b;
  endfunction

  // Speced Illegal: ref to non-local var as an array index in a case inside
  localparam B8 = f_bad_index_case(3);
  function integer f_bad_index_case(input [31:0] a);
    case (TBL[modidx]) inside
      [1:4]: f_bad_index_case = 1;
      default: f_bad_index_case = 2;
    endcase
  endfunction

  // Speced Illegal: ref to non-local var as an array index in a bit select
  localparam logic [3:0] TBL4[3] = '{4'd2, 4'd5, 4'd9};
  localparam B9 = f_bad_index_bit(3);
  function integer f_bad_index_bit(input [31:0] a);
    logic [15:0] x;
    x = 0;
    x[TBL4[modidx]] = 1'b1;
    f_bad_index_bit = 32'(x);
  endfunction
endmodule

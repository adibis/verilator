// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class Pair;
  rand int x;
  rand int y;
endclass

class Modes;
  rand int x;
  rand int y;
  constraint c {x inside {[1 : 3]};}
  function int um();
    return x.rand_mode() + 2 * y.rand_mode();
  endfunction
endclass

class Ordered extends Modes;
  static int seq[$];  // 1 for each bump(), 2 for each randomize(), in order
  static function int bump();
    seq.push_back(1);
    return 0;
  endfunction
  function void pre_randomize();
    seq.push_back(2);
  endfunction
  function int in_method();
    unique case (1)
      randomize(x): return um();
      default: return -2;
    endcase
  endfunction
endclass

module t;
  bit go;
  initial begin
    automatic Pair p = new;
    automatic int y_mode = -1;
    automatic int n = 0;
    fork
      wait (go && p.randomize(x) != 0);
      begin
        // While the wait blocks, other code sees the modes of the user
        #1 y_mode = p.y.rand_mode();
        go = 1;
      end
    join
    `checkd(y_mode, 1);
    `checkd(p.x.rand_mode(), 1);
    `checkd(p.y.rand_mode(), 1);
    // So it does during an intra-assignment delay
    y_mode = -1;
    fork
      n = #2 p.randomize(x);
      #1 y_mode = p.y.rand_mode();
    join
    `checkd(n, 1);
    `checkd(y_mode, 1);
    $write("*-* All Finished *-*\n");
    $finish;
  end

  // An assertion's action blocks and the body of a statement with a sampled value function see
  // the modes of the user after the call returns
  Modes am = new;
  logic clk = 0;
  logic trig = 0;
  int pass_n = -1, fail_n = -1, rose_n = -1;
  always #1 clk = !clk;
  assert property (@(posedge clk) trig) pass_n = am.randomize(x) * 10 + am.um();
  assert property (@(posedge clk) !trig)
  else fail_n = am.randomize(x) * 10 + am.um();
  always @(posedge clk) if ($rose(trig)) rose_n = am.randomize(x) * 10 + am.um();
  initial begin
    am.y = 15;
    trig = 1;
    #2;
    `checkd(pass_n, 13);
    `checkd(fail_n, 13);
    `checkd(rose_n, 13);
    `checkd(am.y, 15);
  end

  // The branch of a unique, unique0 or priority if or case sees the modes of the user after a
  // call in a condition or case item returns, and each condition is evaluated once, in order
  task automatic unique_in_task(Ordered o, output int got);
    unique if (o.randomize(x) != 0) got = o.um();
    else got = -2;
  endtask
  initial begin
    automatic Ordered o = new;
    automatic Modes other = new;
    automatic int got;
    automatic int exp_seq[] = '{2, 1, 2, 1, 2, 1, 2, 1, 2, 1, 2, 2, 2, 2, 2, 2, 2, 2};
    o.y = 15;
    unique if (o.randomize(x) != 0) got = o.um();
    else got = -2;
    `checkd(got, 3);
    repeat (4) begin
      got = -1;
      unique0 if (Ordered::bump() != 0) got = -2;
      else if (o.randomize(x) != 0) got = o.um();
      `checkd(got, 3);
    end
    unique case (1)
      Ordered::bump(): got = -2;
      o.randomize(x): got = o.um();
    endcase
    `checkd(got, 3);
    got = -1;
    unique0 case (1)
      o.randomize(x): got = o.um();
    endcase
    `checkd(got, 3);
    priority case (1)
      o.randomize(x): got = o.um();
      default: got = -2;
    endcase
    `checkd(got, 3);
    unique case (1) inside
      [o.randomize(x) : 1]: got = o.um();
      default: got = -2;
    endcase
    `checkd(got, 3);
    unique0 if (other.randomize() == 0) got = -2;
    else if (o.randomize(x) != 0) got = o.um();
    `checkd(got, 3);
    unique if ((o.randomize(x) with {x > 1;}) != 0) got = o.um();
    else got = -2;
    `checkd(got, 3);
    `checkd(o.in_method(), 3);
    unique_in_task(o, got);
    `checkd(got, 3);
    `checkd(Ordered::seq.size(), exp_seq.size());
    foreach (exp_seq[i]) `checkd(Ordered::seq[i], exp_seq[i]);
    `checkd(o.y, 15);
    `checkd(o.um(), 3);
  end
endmodule

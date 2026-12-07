// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2014 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

module t;

  typedef enum [3:0] {
                     E01 = 1,
                     E03 = 3,
                     E04 = 4,
                     E05 = 5
                     } my_t;

  class Cls;
    rand my_t x;
    rand int unsigned r;
    my_t y = E03;
    constraint c_step {x == y.next(r);}  // <--- Unsupported
  endclass

  my_t q[$] = '{E01, E03};
  int unsigned k = 1;

  initial begin
    my_t m[$];
    m = q.find(e) with (e.prev(k) == E01);  // <--- Unsupported
  end

  byte b = -2;
  byte unsigned u = 200;
  my_t z = E03;

  initial begin
    z = z.next(b);  // <--- Unsupported
    z = z.prev(u + u);  // <--- Unsupported
  end

endmodule

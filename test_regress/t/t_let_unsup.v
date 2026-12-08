// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2023 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

module t;

  let F(int a[2]) = a[0];

  int arr[2] = '{1, 2};

  initial begin
    if (F(arr) != 1) $stop;
    $write("*-* All Finished *-*\n");
    $finish;
  end

endmodule

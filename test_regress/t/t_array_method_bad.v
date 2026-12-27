// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2023 Antmicro Ltd
// SPDX-License-Identifier: CC0-1.0

module t;
  initial begin
    int q[5];
    int qq[$];
    int qd[];

    q.mex;

    // Methods that change an array are not supported on a slice of it
    q[1:2].sort;
    q[1:2].rsort;
    q[1:2].reverse;
    q[1:2].shuffle;
    qq[1:2].sort;
    qq[1:2].push_back(1);
    void'(qq[1:2].pop_front());
    qq[1:2].delete();
    qd[1:2].delete();

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

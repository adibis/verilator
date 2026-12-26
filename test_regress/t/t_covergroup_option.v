// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2023 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

// Test option.name syntax: both declaration-time and runtime assignment.
// Also tests runtime read/write of option.weight, option.goal,
// option.per_instance, option.comment.

// verilog_format: off
`define stop $stop
`define checks(gotv,expv) do if ((gotv) != (expv)) begin $write("%%Error: %s:%0d:  got='%s' exp='%s'\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define checkr(gotv,expv) do if ((gotv) != (expv)) begin $write("%%Error: %s:%0d:  got=%f exp=%f\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

module t;
  logic [3:0] data;

  covergroup cg();
    option.name = "decl_name";
  endgroup

  // Test option.weight, option.goal, option.per_instance, option.comment
  // as runtime-readable/writable fields on a covergroup instance.
  covergroup cg2;
    option.weight = 2;
    option.goal = 90;
    option.per_instance = 1;
    option.comment = "my covergroup";
    cp: coverpoint data;
  endgroup

  // Coverpoint-level options: weight, goal, per_instance, and comment
  covergroup cg3;
    cp: coverpoint data {
      option.weight = 2;
      option.goal = 90;
      option.per_instance = 1;
      option.comment = "cp comment";
      bins lo = {[0:7]};
      bins hi = {[8:15]};
    }
  endgroup

  // Options not set hold their defaults (IEEE 1800-2023 19.7 Table 19-1, 19.7.1 Table 19-3)
  covergroup cg_defaults;
    cp: coverpoint data {
      bins one = {1};
    }
    other: coverpoint data {
      bins two = {2};
    }
    x: cross cp, other;
  endgroup

  cg cov1;
  cg2 cov2;
  cg3 cov3;
  cg_defaults cov4;

  initial begin
    cov1 = new;
    cov1.option.name = "new_cov1_name";
    `checks(cov1.option.name, "new_cov1_name");

    cov2 = new;
    cov2.option.weight = 2;
    cov2.option.goal = 90;
    cov2.option.per_instance = 1;
    cov2.option.comment = "my covergroup";
    `checkd(cov2.option.weight, 2);
    `checkd(cov2.option.goal, 90);
    `checkd(cov2.option.per_instance, 1);
    `checks(cov2.option.comment, "my covergroup");
    data = 5;
    cov2.sample();

    cov3 = new;
    data = 3;
    cov3.sample();
    data = 10;
    cov3.sample();

    cov4 = new;
    // Table 19-1 defaults, at the levels of Table 19-2: all three levels
    `checkd(cov4.option.weight, 1);
    `checkd(cov4.option.goal, 100);
    `checks(cov4.option.comment, "");
    `checkd(cov4.option.at_least, 1);
    `checkd(cov4.cp.option.weight, 1);
    `checkd(cov4.cp.option.goal, 100);
    `checks(cov4.cp.option.comment, "");
    `checkd(cov4.cp.option.at_least, 1);
    `checkd(cov4.x.option.weight, 1);
    `checkd(cov4.x.option.goal, 100);
    `checks(cov4.x.option.comment, "");
    `checkd(cov4.x.option.at_least, 1);
    // Covergroup and coverpoint
    `checkd(cov4.option.auto_bin_max, 64);
    `checkd(cov4.option.detect_overlap, 0);
    `checkd(cov4.cp.option.auto_bin_max, 64);
    `checkd(cov4.cp.option.detect_overlap, 0);
    // Covergroup and cross
    `checkd(cov4.option.cross_num_print_missing, 0);
    `checkd(cov4.option.cross_retain_auto_bins, 1);
    `checkd(cov4.x.option.cross_num_print_missing, 0);
    `checkd(cov4.x.option.cross_retain_auto_bins, 1);
    // Covergroup only
    `checkd(cov4.option.per_instance, 0);
    `checkd(cov4.option.get_inst_coverage, 0);
    // Table 19-3 defaults of the covergroup type, at the levels of Table 19-4
    `checkd(cg_defaults::type_option.weight, 1);
    `checkd(cg_defaults::type_option.goal, 100);
    `checks(cg_defaults::type_option.comment, "");
    `checkd(cg_defaults::type_option.strobe, 0);
    `checkd(cg_defaults::type_option.merge_instances, 0);
    `checkd(cg_defaults::type_option.distribute_first, 0);
    `checkr(cg_defaults::type_option.real_interval, 1.0);

    $write("*-* All Finished *-*\n");
    $finish;
  end

endmodule

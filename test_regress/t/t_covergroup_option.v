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

  // Options read back as declared; those of the covergroup that are defaults of its coverpoints
  // and crosses (IEEE 1800-2023 19.7 Table 19-2) read back from them too, unless they declare
  // their own
  covergroup cg_values;
    option.goal = 90;
    option.comment = "declared";
    option.auto_bin_max = 5;
    option.detect_overlap = 1;
    option.cross_num_print_missing = 4;
    option.cross_retain_auto_bins = 0;
    type_option.goal = 80;
    type_option.comment = "type";
    cp: coverpoint data {
      bins one = {1};
    }
    own: coverpoint data {
      option.auto_bin_max = 3;
      option.detect_overlap = 0;
      bins two = {2};
    }
    x: cross cp, own;
    y: cross cp, own{
      option.cross_num_print_missing = 2;
      option.cross_retain_auto_bins = 1;
    }
  endgroup

  cg cov1;
  cg2 cov2;
  cg3 cov3;
  cg_values cov5;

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

    cov5 = new;
    `checkd(cov5.option.goal, 90);
    `checks(cov5.option.comment, "declared");
    `checkd(cov5.option.auto_bin_max, 5);
    `checkd(cov5.option.detect_overlap, 1);
    `checkd(cov5.option.cross_num_print_missing, 4);
    `checkd(cov5.option.cross_retain_auto_bins, 0);
    `checkd(cg_values::type_option.goal, 80);
    `checks(cg_values::type_option.comment, "type");
    `checkd(cov5.cp.option.auto_bin_max, 5);
    `checkd(cov5.cp.option.detect_overlap, 1);
    `checks(cov5.cp.option.comment, "");
    `checkd(cov5.own.option.auto_bin_max, 3);
    `checkd(cov5.own.option.detect_overlap, 0);
    `checkd(cov5.x.option.cross_num_print_missing, 4);
    `checkd(cov5.x.option.cross_retain_auto_bins, 0);
    `checkd(cov5.y.option.cross_num_print_missing, 2);
    `checkd(cov5.y.option.cross_retain_auto_bins, 1);

    $write("*-* All Finished *-*\n");
    $finish;
  end

endmodule

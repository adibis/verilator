// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Aditya Shevade
// SPDX-License-Identifier: CC0-1.0

// Bins of a set_covergroup_expression: the values of an array, evaluated when the covergroup
// is constructed (IEEE 1800-2023 19.5.1.2)

// verilog_format: off
`define stop $stop
`define checkr(gotv,expv) do if ((gotv) != (expv)) begin $write("%%Error: %s:%0d:  got=%f exp=%f\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

module t;
  typedef int queue_t[$];

  queue_t q = '{2, 4, 6};
  int dyn[] = '{1, 3, 5};
  int fixed[3] = '{7, 8, 9};
  queue_t indexed[3] = '{'{1}, '{3, 5}, '{7}};
  int index = 0;

  // One bin, a bin per value, and a fixed number of bins
  covergroup cg_groupings with function sample (int value);
    single: coverpoint value {
      bins b = q;
    }
    values: coverpoint value {
      bins b[] = dyn;
    }
    sized: coverpoint value {
      bins b[2] = fixed;
    }
    // A bin per value, once each, whatever the order and repeats in the array
    repeats: coverpoint value {
      bins b[] = queue_t'{6, 2, 6};
    }
    // A wildcard bin of two-state values matches each exactly
    wild: coverpoint value {
      wildcard bins b[] = dyn;
    }
    // The array is evaluated once, so the side effect happens once
    once: coverpoint value {
      bins b[] = indexed[++index];
    }
  endgroup

  // A constructor argument; ignore and illegal bins remove their values from the others; a guard
  covergroup cg_kinds(input queue_t arg) with function sample (int value, bit gate);
    cp: coverpoint value {
      bins b[] = arg;
      ignore_bins ign = q;
      illegal_bins ill[] = indexed[2];
      bins guarded[] = fixed iff (gate);
    }
  endgroup

  // Values not of the coverpoint's type are not its values (IEEE 1800-2023 19.5.7)
  bit [99:0] wide[$] = '{100'd5, 100'd1 << 80};
  int negative[$] = '{-1, 3};
  covergroup cg_domain with function sample (bit [3:0] value);
    wide_cp: coverpoint value {
      bins b[] = wide;
    }
    negative_cp: coverpoint value {
      bins b[] = negative;
    }
  endgroup

  // A cross selecting the bin of a set_covergroup_expression
  covergroup cg_cross with function sample (int a, bit b);
    ca: coverpoint a {
      bins low = q;
      bins high = {9};
    }
    cb: coverpoint b;
    x: cross ca, cb{bins low_set = binsof (ca.low) && binsof (cb) intersect {1};}
  endgroup

  class base_t;
    queue_t inherited = '{2, 4};
  endclass

  // An embedded covergroup reads its object's members
  class source_t extends base_t;
    queue_t values = '{1, 3};

    covergroup cg_members with function sample (int value);
      own: coverpoint value {
        bins b[] = this.values;
      }
      parent: coverpoint value {
        bins b[] = inherited;
      }
    endgroup

    function new();
      cg_members = new;
    endfunction
  endclass

  cg_groupings groupings = new;
  cg_kinds kinds = new('{1, 2, 3});
  cg_domain domain = new;
  cg_cross crosses = new;
  source_t source = new;

  initial begin
    `checkd(index, 1);
    // Values the array gets later are not the bins'
    q.push_back(8);
    groupings.sample(8);
    `checkr(groupings.single.get_inst_coverage(), 0.0);
    // 7 | 8, 9
    `checkr(groupings.sized.get_inst_coverage(), 50.0);
    groupings.sample(4);
    `checkr(groupings.single.get_inst_coverage(), 100.0);
    groupings.sample(3);
    `checkr(groupings.values.get_inst_coverage(), 100.0 / 3);
    `checkr(groupings.once.get_inst_coverage(), 50.0);
    groupings.sample(7);
    `checkr(groupings.sized.get_inst_coverage(), 100.0);
    groupings.sample(6);
    `checkr(groupings.repeats.get_inst_coverage(), 50.0);
    groupings.sample(5);
    `checkr(groupings.once.get_inst_coverage(), 100.0);
    `checkr(groupings.wild.get_inst_coverage(), 200.0 / 3);

    // b[1], b[3], guarded[8], guarded[9]: 2 is ignored, 7 illegal
    kinds.sample(1, 0);
    kinds.sample(8, 0);
    `checkr(kinds.cp.get_inst_coverage(), 25.0);
    kinds.sample(8, 1);
    `checkr(kinds.cp.get_inst_coverage(), 50.0);

    // Not 15, of neither -1 nor 2**80
    domain.sample(15);
    `checkr(domain.wide_cp.get_inst_coverage(), 0.0);
    `checkr(domain.negative_cp.get_inst_coverage(), 0.0);
    domain.sample(5);
    domain.sample(3);
    `checkr(domain.get_inst_coverage(), 100.0);

    // low_set, and the automatic <low,auto[0]>, <high,auto[0]> and <high,auto[1]>
    crosses.sample(4, 0);
    `checkr(crosses.x.get_inst_coverage(), 25.0);
    crosses.sample(6, 1);
    `checkr(crosses.x.get_inst_coverage(), 50.0);

    source.cg_members.sample(3);
    source.cg_members.sample(4);
    `checkr(source.cg_members.get_inst_coverage(), 50.0);

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

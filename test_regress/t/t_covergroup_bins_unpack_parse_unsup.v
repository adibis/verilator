// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2026 Antmicro
// SPDX-License-Identifier: CC0-1.0

module t;
  covergroup cg_parse_unsup with function sample (bit [3:0] value, bit gate);
    transitions: coverpoint value {
      bins gated[] = (1 => 2) iff (gate);
      ignore_bins ignored_gated = (3 => 4) iff (gate);
      illegal_bins illegal_gated[] = (5 => 6) iff (gate);
      wildcard bins wild = (1 => 2);
      wildcard bins wild_array[] = (1 => 2), (3 => 4) iff (gate);
      wildcard ignore_bins wild_ignored[] = (5 => 6);
      wildcard illegal_bins wild_illegal = (7 => 8) iff (gate);
      bins ranged = ([1 : 2], [3 : 4] => 5);
    }
    defaults: coverpoint value {
      illegal_bins illegal_gated[2] = default iff (gate);
    }
    // A sequence of more than 64 values is matched from a table
    // verilog_format: off
    long_sequence: coverpoint value {
      bins long_rise = (
        0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 =>
        0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 =>
        0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 =>
        0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 => 0 => 1 => 2
      );
      bins others = default sequence;
    }
    // verilog_format: on
    // A repetition is matched as its item once
    repetition: coverpoint value {
      bins goto_rise = (1 => 2 [-> 1]);
      bins others = default sequence;
    }
  endgroup

  cg_parse_unsup parse_cov = new;
endmodule

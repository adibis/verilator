// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain
// SPDX-FileCopyrightText: 2026 Antmicro
// SPDX-License-Identifier: CC0-1.0

module t;
  typedef int queue_t[$];

  queue_t values = '{3, 7, 11};
  queue_t other_values = '{5, 9, 13};

  covergroup cg_default with function sample (int value);
    cp: coverpoint value {
      bins remaining[2] = default;
    }
  endgroup

  // A cast of an unpacked concatenation of arrays.
  covergroup cg_concat with function sample (int value);
    cp: coverpoint value {
      bins unpacked_concat[] = queue_t'({values, other_values});
    }
  endgroup

  // Packed arrays are legal, including constants, but must not become one scalar bin.
  typedef logic [2:1][4:0] packed_t;
  packed_t packed_values;
  localparam packed_t PACKED_VALUES = {5'd3, 5'd7};
  typedef logic [4:0] vector_t;
  vector_t vector_values;
  typedef real real_array_t[2];
  real_array_t real_values = '{1.5, 2.5};
  vector_t four_state_values[$] = '{5'b0x001, 5'd7};
  real real_value;
  covergroup cg_types;
    cp: coverpoint packed_values[1] {
      bins packed_array[] = packed_values;
      bins packed_constant[] = PACKED_VALUES;
      bins packed_single = PACKED_VALUES;
      bins packed_sized[2] = PACKED_VALUES;
      bins vector_array[] = vector_values;
      bins brace_select[] = {4'd1, 4'd2}[3:0];
      bins real_array[] = real_values;
      wildcard bins four_state[] = four_state_values;
    }
    cp_real: coverpoint real_value {
      bins integer_array[] = values;
    }
  endgroup
  cg_types types_cov = new;

  cg_default default_cov = new;
  cg_concat concat_cov = new;
endmodule

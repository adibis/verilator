// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 Wilson Snyder
// SPDX-License-Identifier: CC0-1.0

module t;
  // Data type keys are legal in array patterns (IEEE 1800-2023 10.9.1), but only
  // supported in structure and fixed-size array patterns
  logic [3:0] vec = '{logic : 1, default : 0};
  int fixq[2][$] = '{int : 7};
  struct {int q[$];} fixs[2] = '{int : 8};
  int assoc[int] = '{int : 2};
  int wild[*] = '{int : 3};
  int dt[] = '{int : 4};
  int qt[$] = '{int : 5};
  int dyn[];
  initial dyn = new[2] ('{int : 6});
  // Nor where a key is real, an element holds a structure, or no key matches an element
  typedef enum {A, B} e_t;
  real reals[2] = '{real : 1.0};
  struct {int a;} structs[2][2] = '{int : 1};
  int defaulted[2][2] = '{byte : 1, default : 0};
  int indexed[3] = '{0 : 1, byte : 2};
  byte unsigned unsigned_b[2] = '{byte : 3};
  int ai[2] = '{integer : 9};
  e_t ae[2] = '{int : 1};
  logic [31:0] al[2] = '{int : 7};
  bit [3:0][0:0] ap = '{bit : 1'b1};
endmodule

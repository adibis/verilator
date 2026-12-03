// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2025 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
// verilog_format: on

class AssocIntegralWide;

  rand bit [31:0] assoc_array[bit[64:0]];
  rand bit [31:0] assoc_array_128[bit[128:0]];
  rand bit [31:0] assoc_array_2d[bit[64:0]][bit[128:0]];

  constraint valid_entries {
      assoc_array[65'd6] == 32'd8;
      assoc_array[65'h1FFFFFFFFFFFFFFFF] == 32'hDEADBEEF;

      assoc_array_128[129'd6] == 32'd16;
      assoc_array_128[129'h1FFFFFFFFFFFFFFFFFFFFFFFF] == 32'hCAFEBABE;

      assoc_array_2d[65'd6][129'd6] == 32'd32;
      assoc_array_2d[65'h1FFFFFFFFFFFFFFFF][129'h1FFFFFFFFFFFFFFFFFFFFFFFF] == 32'hBADF00D;
  }

  // Constructor to initialize arrays
  function new();
    assoc_array[65'd0] = 32'd0;
    assoc_array[65'd6] = 32'd0;
    assoc_array[65'h1FFFFFFFFFFFFFFFF] = 32'd0;

    assoc_array_128[129'd0] = 32'd0;
    assoc_array_128[129'd6] = 32'd0;
    assoc_array_128[129'h1FFFFFFFFFFFFFFFFFFFFFFFF] = 32'd0;

    assoc_array_2d[65'd6][129'd6] = 32'd0;
    assoc_array_2d[65'h1FFFFFFFFFFFFFFFF][129'h1FFFFFFFFFFFFFFFFFFFFFFFF] = 32'd0;
  endfunction

  // Self-check function to verify constraints
  function void self_check();
    if (assoc_array[65'd6] != 32'd8)
      $stop;
    if (assoc_array[65'h1FFFFFFFFFFFFFFFF] != 32'hDEADBEEF)
      $stop;

    if (assoc_array_128[129'd6] != 32'd16)
      $stop;
    if (assoc_array_128[129'h1FFFFFFFFFFFFFFFFFFFFFFFF] != 32'hCAFEBABE)
      $stop;

    if (assoc_array_2d[65'd6][129'd6] != 32'd32)
      $stop;
    if (assoc_array_2d[65'h1FFFFFFFFFFFFFFFF][129'h1FFFFFFFFFFFFFFFFFFFFFFFF] != 32'hBADF00D)
      $stop;
  endfunction

endclass

class AssocStringWide;

  rand bit [31:0] array_32[string];
  rand bit [31:0] array_64[string];
  rand bit [31:0] array_96[string];
  rand bit [31:0] array_128[string];

  constraint valid_entries {
    // <= 32 bits
    array_32["pv"] == 32'd10;
    // > 32 and <= 64 bits
    array_64["verilog"] == 32'd20;
    // > 32 and <= 64 bits
    array_96["verilator"] == 32'd30;
    // > 64 and <= 96 bits
    array_128["systemverilog"] == 32'd40;
  }

  function new();
    array_32["pv"] = 32'd0;
    array_64["verilog"] = 32'd0;
    array_96["verilator"] = 32'd0;
    array_128["systemverilog"] = 32'd0;
  endfunction

  function void self_check();
    if (array_32["pv"] != 32'd10) $stop;
    if (array_64["verilog"] != 32'd20) $stop;
    if (array_96["verilator"] != 32'd30) $stop;
    if (array_128["systemverilog"] != 32'd40) $stop;
  endfunction

endclass

typedef struct {rand bit [6:0] x;} long_elem_t;

class LongKeyObj;
  rand bit [6:0] x;
endclass

class LongKeyHolder;
  rand LongKeyObj obj = new;
endclass

class AssocStringLong;

  rand bit [6:0] scalars[string];
  rand long_elem_t elems[string];
  rand bit [6:0] lengths[string];
  rand LongKeyObj objs[string];
  rand LongKeyHolder holders[string];
  rand bit [6:0] lits[string];
  string key1 = "abcdefghijklmnop_1";
  string key2 = "abcdefghijklmnop_2";

  constraint by_key {
    holders[key1].obj.x == 7'd11;
    holders[key2].obj.x == 7'd22;
    lits["abcdefghijklmnop_1"] == 7'd33;
    lits["abcdefghijklmnop_2"] == 7'd44;
    lits["ab"] == 7'd55;
    lits["cd\000"] == 7'd77;
  }

  constraint valid_entries {
    foreach (scalars[k]) scalars[k] == 7'(k[k.len() - 1]);
    foreach (elems[k]) elems[k].x == 7'(k[k.len() - 1]);
    foreach (lengths[k]) lengths[k] == 7'(k.len());
    foreach (objs[k]) objs[k].x == 7'(k[k.len() - 1]);
  }

  function new();
    // Keys longer than 16 characters sharing their first 16
    scalars["abcdefghijklmnop_1"] = 7'd0;
    scalars["abcdefghijklmnop_2"] = 7'd0;
    scalars["abcdefghijklmnop"] = 7'd0;
    scalars["ab"] = 7'd0;
    elems["abcdefghijklmnop_1"] = '{x: 7'd0};
    elems["abcdefghijklmnop_2"] = '{x: 7'd0};
    // Keys holding a NUL character
    lengths["a"] = 7'd0;
    lengths[$sformatf("%c%s", 8'h00, "a")] = 7'd0;
    lengths[$sformatf("%c%c", 8'h01, 8'h00)] = 7'd0;
    objs["abcdefghijklmnop_1"] = new;
    objs["abcdefghijklmnop_2"] = new;
    holders[key1] = new;
    holders[key2] = new;
    lits["abcdefghijklmnop_1"] = 7'd0;
    lits["abcdefghijklmnop_2"] = 7'd0;
    lits["abcdefghijklmnop_3"] = 7'd0;
    lits["ab"] = 7'd0;
    lits["cd"] = 7'd0;
  endfunction

  function void self_check();
    foreach (scalars[k]) `checkd(scalars[k], 7'(k[k.len() - 1]));
    foreach (elems[k]) `checkd(elems[k].x, 7'(k[k.len() - 1]));
    `checkd(lengths.num(), 3);
    foreach (lengths[k]) `checkd(lengths[k], 7'(k.len()));
    foreach (objs[k]) `checkd(objs[k].x, 7'(k[k.len() - 1]));
    `checkd(holders[key1].obj.x, 7'd11);
    `checkd(holders[key2].obj.x, 7'd22);
    `checkd(lits["abcdefghijklmnop_1"], 7'd33);
    `checkd(lits["abcdefghijklmnop_2"], 7'd44);
    `checkd(lits["ab"], 7'd55);
    `checkd(lits["cd"], 7'd77);
  endfunction

endclass

// Static arrays and arrays named in a unique constraint keep their string keys unnumbered
class AssocStringRaw;
  static rand bit [6:0] statics[string];
  static rand LongKeyObj static_objs[string];
  rand bit [6:0] uniq[string];
  rand bit [6:0] packed_keys[string];
  rand bit [6:0] inline_uniq[string];
  string key1 = "first_long_key_abc";
  string key2 = "second_long_key_ab";
  bit [15:0] packed_key = 16'h4142;

  constraint raw_keys {
    statics[key1] == 7'd1;
    statics[key2] == 7'd2;
    statics[packed_key] == 7'd4;
    statics["AB"] == 7'd4;
    foreach (static_objs[k]) static_objs[k].x == 7'd5;
    unique {uniq};
    uniq[key1] < 7'd2;
    uniq[key2] < 7'd2;
    packed_keys[packed_key] == 7'd3;
  }

  function new();
    uniq[key1] = 7'd0;
    uniq[key2] = 7'd0;
    packed_keys["AB"] = 7'd0;
    inline_uniq[key1] = 7'd0;
    inline_uniq[key2] = 7'd0;
  endfunction
endclass

// Keys added after construction to arrays named in a unique constraint
class UniqueLate;
  rand bit [6:0] longs[string];
  rand bit [6:0] shorts[string];
  constraint c {
    unique {longs};
    unique {shorts};
    foreach (shorts[k]) shorts[k] < 7'd3;
  }
  function new();
    longs["first_long_key_abc"] = 7'd0;
    longs["second_long_key_ab"] = 7'd0;
    shorts["a"] = 7'd0;
  endfunction
endclass

module t_constraint_assoc_arr_wide;

  AssocIntegralWide integral_wide;
  AssocStringWide string_wide;
  AssocStringLong string_long;

  int success;
  initial begin

    integral_wide = new();
    string_wide = new();

    success = integral_wide.randomize();
    if (success != 1) $stop;
    integral_wide.self_check();

    success = string_wide.randomize();
    if (success != 1) $stop;
    string_wide.self_check();

    string_long = new();
    success = string_long.randomize();
    `checkd(success, 1);
    string_long.self_check();
    success = string_long.randomize() with {lits["abcdefghijklmnop_3"] == 7'd66;};
    `checkd(success, 1);
    `checkd(string_long.lits["abcdefghijklmnop_3"], 7'd66);
    begin
      automatic AssocStringRaw raw;
      automatic AssocStringRaw raw_copy;
      AssocStringRaw::statics["first_long_key_abc"] = 7'd0;
      AssocStringRaw::statics["second_long_key_ab"] = 7'd0;
      AssocStringRaw::statics["AB"] = 7'd0;
      AssocStringRaw::static_objs["first_long_key_abc"] = new;
      raw = new;
      raw.uniq.rand_mode(1);
      success = raw.randomize();
      `checkd(success, 1);
      `checkd(AssocStringRaw::statics["first_long_key_abc"], 7'd1);
      `checkd(AssocStringRaw::statics["second_long_key_ab"], 7'd2);
      `checkd(raw.uniq["first_long_key_abc"] != raw.uniq["second_long_key_ab"], 1'b1);
      `checkd(raw.packed_keys["AB"], 7'd3);
      `checkd(AssocStringRaw::statics["AB"], 7'd4);
      `checkd(AssocStringRaw::static_objs["first_long_key_abc"].x, 7'd5);
      success = raw.randomize() with {
        unique {inline_uniq};
        inline_uniq[key1] < 7'd2;
        inline_uniq[key2] < 7'd2;
      };
      `checkd(success, 1);
      `checkd(raw.inline_uniq[raw.key1] != raw.inline_uniq[raw.key2], 1'b1);
      raw_copy = new raw;
      success = raw_copy.randomize();
      `checkd(success, 1);
      `checkd(raw_copy.uniq[raw_copy.key1] != raw_copy.uniq[raw_copy.key2], 1'b1);
    end
    begin
      automatic UniqueLate late = new;
      late.shorts["b"] = 7'd0;
      late.shorts["c"] = 7'd0;
      late.longs["third_long_key_ab"] = 7'd0;
      repeat (5) begin
        success = late.randomize();
        `checkd(success, 1);
        `checkd(late.shorts["a"] != late.shorts["b"], 1'b1);
        `checkd(late.shorts["b"] != late.shorts["c"], 1'b1);
        `checkd(late.shorts["a"] != late.shorts["c"], 1'b1);
        `checkd(late.longs["first_long_key_abc"] != late.longs["second_long_key_ab"], 1'b1);
      end
    end
    // Long keys added after construction
    string_long.scalars["abcdefghijklmnop_3"] = 7'd0;
    string_long.scalars["abcdefghijklmnop_4"] = 7'd0;
    success = string_long.randomize();
    `checkd(success, 1);
    string_long.self_check();

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

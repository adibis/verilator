// DESCRIPTION: Verilator: Verilog Test module
//
// This file ONLY is placed under the Creative Commons Public Domain.
// SPDX-FileCopyrightText: 2026 PlanV GmbH
// SPDX-License-Identifier: CC0-1.0

// verilog_format: off
`define stop $stop
`define checkd(gotv,expv) do if ((gotv) !== (expv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d\n", `__FILE__,`__LINE__, (gotv), (expv)); `stop; end while(0);
`define check_range(gotv,minv,maxv) do if ((gotv) < (minv) || (gotv) > (maxv)) begin $write("%%Error: %s:%0d:  got=%0d exp=%0d-%0d\n", `__FILE__,`__LINE__, (gotv), (minv), (maxv)); `stop; end while(0);
// verilog_format: on

class DistScalar;
  rand bit [7:0] x;
  constraint c {
    x dist {
      8'd0 := 1,
      8'd255 := 3
    };
  }
endclass

class DistRange;
  rand bit [7:0] x;
  constraint c {
    x dist {
      [8'd0 : 8'd9] :/ 1,
      [8'd10 : 8'd19] :/ 3
    };
  }
endclass

class DistZeroWeight;
  rand bit [7:0] x;
  constraint c {
    x dist {
      8'd0 := 0,
      8'd1 := 1,
      8'd2 := 1
    };
  }
endclass

class DistAllZeroWeight;
  rand bit [7:0] x;
  constraint c {
    x dist {
      8'd0 := 0,
      8'd1 := 0,
      8'd2 := 0
    };
  }
endclass

class DistVarWeight;
  rand bit [7:0] x;
  int w1, w2;
  constraint c {
    x dist {
      8'd0 := w1,
      8'd255 := w2
    };
  }
endclass

class DistVarWeightRange;
  rand bit [7:0] x;
  int w1, w2;
  constraint c {
    x dist {
      [8'd0 : 8'd9] :/ w1,
      [8'd10 : 8'd19] :/ w2
    };
  }
endclass

class DistDefault;
  rand bit [7:0] x;
  constraint c {x dist {8'd1 := 1, [8'd2 : 8'd5] :/ 2, default :/ 1};}
endclass

class DistDefaultZero;
  rand bit [7:0] x;
  constraint c {x dist {8'd5 := 1, [8'd10 : 8'd12] := 1, default :/ 0};}
endclass

class DistDefaultVarWeight;
  rand bit [7:0] x;
  int wd = 3;
  constraint c {x dist {8'd7 := 0, [8'd0 : 8'd5] :/ 1, default :/ wd};}
endclass

class DistDefaultOnly;
  rand bit [7:0] x;
  constraint c {x dist {default :/ 1}; x > 8'd200;}
endclass

class DistDefaultSigned;
  rand bit signed [7:0] x;
  constraint c {x dist {[-8'sd2 : 8'sd2] :/ 1, default :/ 1};}
endclass

class DistVarWeightWithExclusion;
  rand bit [7:0] x;
  constraint c {
    x dist {
      8'd13 := 10,
      8'd10 := 2
    };
  }
  constraint excl {x != 8'd13;}
endclass

module t;
  initial begin
    DistScalar sc;
    DistRange rg;
    DistZeroWeight zw;
    DistAllZeroWeight azw;
    DistVarWeight vw;
    DistVarWeightRange vwr;
    DistVarWeightWithExclusion vwwe;
    int count_high;
    int count_range_high;
    int total;
    int randomize_result;

    total = 2000;

    // := scalar weights: expect ~75% for value 255
    sc = new;
    count_high = 0;
    repeat (total) begin
      randomize_result = sc.randomize();
      `checkd(randomize_result, 1);
      if (sc.x == 8'd255) count_high++;
      else `checkd(sc.x, 0);
    end
    `check_range(count_high, total * 60 / 100, total * 90 / 100);

    // :/ range weights: expect ~75% in [10:19]
    rg = new;
    count_range_high = 0;
    repeat (total) begin
      randomize_result = rg.randomize();
      `checkd(randomize_result, 1);
      if (rg.x >= 8'd10 && rg.x <= 8'd19) count_range_high++;
      else if (rg.x > 8'd9) begin
        $write("%%Error: x=%0d outside valid range [0:19]\n", rg.x);
        `stop;
      end
    end
    `check_range(count_range_high, total * 60 / 100, total * 90 / 100);

    // Zero weight: value 0 must never appear
    zw = new;
    repeat (total) begin
      randomize_result = zw.randomize();
      `checkd(randomize_result, 1);
      if (zw.x == 8'd0) begin
        $write("%%Error: zero-weight value 0 was selected\n");
        `stop;
      end
      `check_range(zw.x, 1, 2);
    end

    // All-zero weights: dist constraint is effectively unconstrained, randomize succeeds
    azw = new;
    repeat (20) begin
      randomize_result = azw.randomize();
      `checkd(randomize_result, 1);
    end

    // Variable := scalar weights: w1=1, w2=3 => expect ~75% for value 255
    vw = new;
    vw.w1 = 1;
    vw.w2 = 3;
    count_high = 0;
    repeat (total) begin
      randomize_result = vw.randomize();
      `checkd(randomize_result, 1);
      if (vw.x == 8'd255) count_high++;
      else `checkd(vw.x, 0);
    end
    `check_range(count_high, total * 60 / 100, total * 90 / 100);

    // Variable :/ range weights: w1=1, w2=3 => expect ~75% in [10:19]
    vwr = new;
    vwr.w1 = 1;
    vwr.w2 = 3;
    count_range_high = 0;
    repeat (total) begin
      randomize_result = vwr.randomize();
      `checkd(randomize_result, 1);
      if (vwr.x >= 8'd10 && vwr.x <= 8'd19) count_range_high++;
      else if (vwr.x > 8'd9) begin
        $write("%%Error: x=%0d outside valid range [0:19]\n", vwr.x);
        `stop;
      end
    end
    `check_range(count_range_high, total * 60 / 100, total * 90 / 100);

    // Default item: every value no other item holds, weighted as one range
    begin
      automatic DistDefault dd = new;
      automatic int seen[int];
      repeat (total) begin
        randomize_result = dd.randomize();
        `checkd(randomize_result, 1);
        if (dd.x > 8'd5) seen[int'(dd.x)]++;
      end
      `check_range(seen.sum(), total * 15 / 100, total * 35 / 100);
      `check_range(seen.size(), 100, 250);
    end

    // Zero-weight default item: only the values of the other items, in any item order
    begin
      automatic DistDefaultZero ddz = new;
      bit [7:0] v;
      repeat (20) begin
        randomize_result = ddz.randomize();
        `checkd(randomize_result, 1);
        `checkd(ddz.x == 8'd5 || (ddz.x >= 8'd10 && ddz.x <= 8'd12), 1'b1);
        randomize_result = std::randomize(v) with {v dist {default :/ 0, 8'd9 := 1};};
        `checkd(randomize_result, 1);
        `checkd(v, 9);
      end
    end

    // Runtime default weight; a value listed with zero weight stays excluded
    begin
      automatic DistDefaultVarWeight ddv = new;
      count_high = 0;
      repeat (total) begin
        randomize_result = ddv.randomize();
        `checkd(randomize_result, 1);
        `checkd(ddv.x != 8'd7, 1'b1);
        if (ddv.x > 8'd5) count_high++;
      end
      `check_range(count_high, total * 60 / 100, total * 90 / 100);
    end

    // Default item alone holds every value
    begin
      automatic DistDefaultOnly ddo = new;
      bit [7:0] v;
      repeat (20) begin
        randomize_result = ddo.randomize();
        `checkd(randomize_result, 1);
        `checkd(ddo.x > 8'd200, 1'b1);
        randomize_result = std::randomize(v) with {v dist {default :/ 1}; v > 8'd200;};
        `checkd(randomize_result, 1);
        `checkd(v > 8'd200, 1'b1);
      end
    end

    // Signed expression: the default item holds the values below and above [-2:2]
    begin
      automatic DistDefaultSigned dds = new;
      count_high = 0;
      repeat (total) begin
        randomize_result = dds.randomize();
        `checkd(randomize_result, 1);
        if (dds.x < -8'sd2) count_high++;
      end
      `check_range(count_high, total * 10 / 100, total * 40 / 100);
    end

    vwwe = new;
    repeat (total) begin
      randomize_result = vwwe.randomize();
      `checkd(randomize_result, 1);
      `checkd(vwwe.x, 8'd10);
    end

    $write("*-* All Finished *-*\n");
    $finish;
  end
endmodule

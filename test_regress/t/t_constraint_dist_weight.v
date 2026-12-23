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
      8'd2 := 0,
      [8'd3 : 8'd4] :/ 0
    };
  }
endclass

class DistAllZeroGuard;
  rand bit [7:0] x;
  rand bit [7:0] y;
  constraint c {
    y > 8'd3 ->
    x dist {8'd0 := 0};
  }
endclass

class DistAllZeroSoft;
  rand bit [7:0] x;
  rand bit [7:0] y;
  constraint c {
    soft x dist {8'd0 := 0};
    soft y > 8'd3 -> x dist {8'd0 := 0};
    y > 8'd3 -> soft x dist {8'd0 := 0};
    y == 8'd5;
  }
endclass

class DistAllZeroShrink;
  rand bit [7:0] q[$];
  constraint c {
    q.size() == 0;
    foreach (q[i]) q[i] dist {8'd0 := 0};
  }
endclass

class DistAllZeroMember;
  rand bit [7:0] v;
  static rand bit [7:0] s;
  constraint c {
    v dist {
      8'd0 := 0
    };
  }
  constraint cs {
    s dist {
      8'd0 := 0
    };
  }
endclass

class DistAllZeroOwner;
  rand DistAllZeroMember m;
  rand bit [7:0] x;
  constraint c {x == 8'd3;}
  function new;
    m = new;
  endfunction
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

    // All-zero weights: no value may be chosen, so randomize fails
    azw = new;
    randomize_result = azw.randomize();
    `checkd(randomize_result, 0);

    // An implication into an all-zero dist forbids its condition
    begin
      DistAllZeroGuard azg;
      azg = new;
      repeat (20) begin
        randomize_result = azg.randomize();
        `checkd(randomize_result, 1);
        `checkd(azg.y > 8'd3, 0);
      end
    end

    // A soft all-zero dist is dropped
    begin
      DistAllZeroSoft azs;
      azs = new;
      repeat (20) begin
        randomize_result = azs.randomize();
        `checkd(randomize_result, 1);
        `checkd(azs.y, 5);
      end
    end

    // A foreach adds nothing for elements the size constraint removes
    begin
      DistAllZeroShrink azq;
      azq = new;
      azq.q = '{8'd1, 8'd2};
      randomize_result = azq.randomize();
      `checkd(randomize_result, 1);
      `checkd(azq.q.size(), 0);
    end

    // A member object's constraint that is off does not apply
    begin
      DistAllZeroOwner azo;
      azo = new;
      azo.m.c.constraint_mode(0);
      azo.m.cs.constraint_mode(0);
      randomize_result = azo.randomize();
      `checkd(randomize_result, 1);
      `checkd(azo.x, 3);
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

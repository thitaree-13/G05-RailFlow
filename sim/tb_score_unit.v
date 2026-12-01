// tb_score_unit.v -- R-22 (+100), R-23 (-50, not below 0), R-26 (bonus), R-34 (best score)
`timescale 1ns/1ps
`include "railflow_pkg.vh"
module tb_score_unit;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst = 1, new_g = 0, ok = 0, bad = 0, clr = 0, in_end = 0, load = 0, restore = 0;
    reg [7:0] tl = 0;
    reg [1:0] hp = 0;
    wire [26:0] score, best;
    score_unit dut (.clk(clk), .rst(rst), .new_game_p(new_g), .lvl_load_p(load), .restore_p(restore), .arrive_ok_p(ok), .arrive_bad_p(bad),
                    .clear_p(clr), .time_left(tl), .hearts(hp), .in_end(in_end), .score(score), .best(best));
    integer errors = 0;
    initial begin
        @(negedge clk); rst = 0;
        ok = 1; @(negedge clk); ok = 0;
        if (score != 100) begin $display("FAIL R-22 +100 gave %0d", score); errors = errors + 1; end
        bad = 1; @(negedge clk); bad = 0;
        if (score != 50) begin $display("FAIL R-23 100-50 gave %0d", score); errors = errors + 1; end
        bad = 1; @(negedge clk); bad = 0;
        if (score != 0) begin $display("FAIL R-23 50-50 gave %0d", score); errors = errors + 1; end
        bad = 1; @(negedge clk); bad = 0;
        if (score != 0) begin $display("FAIL R-23 score went below 0 (%0d)", score); errors = errors + 1; end
        tl = 45; hp = 2; clr = 1; @(negedge clk); clr = 0;
        if (score != 650) begin $display("FAIL R-26 bonus 45 s + 2 hearts gave %0d (want 650)", score); errors = errors + 1; end
        tl = 255; hp = 3; clr = 1; @(negedge clk); clr = 0;
        if (score != 650 + 2550 + 300) begin $display("FAIL R-26 max bonus gave %0d", score); errors = errors + 1; end
        // R-34 best score: only taken at END, survives a new game and CPU_RESET
        if (best != 0) begin $display("FAIL R-34 best must not change outside END"); errors = errors + 1; end
        in_end = 1; @(negedge clk); in_end = 0;
        if (best != 3500) begin $display("FAIL R-34 best at END = %0d (want 3500)", best); errors = errors + 1; end
        new_g = 1; @(negedge clk); new_g = 0;
        if (score != 0) begin $display("FAIL new game should clear score"); errors = errors + 1; end
        ok = 1; @(negedge clk); ok = 0;
        in_end = 1; @(negedge clk); in_end = 0;
        if (best != 3500) begin $display("FAIL R-34 a lower score replaced the best (%0d)", best); errors = errors + 1; end
        // TRY AGAIN: score back to what it was at the level start
        load = 1; @(negedge clk); load = 0;                  // level starts at 100
        ok = 1; @(negedge clk); ok = 0; ok = 1; @(negedge clk); ok = 0;
        if (score != 300) begin $display("FAIL score before restore %0d", score); errors = errors + 1; end
        restore = 1; @(negedge clk); restore = 0;
        if (score != 100) begin $display("FAIL TRY AGAIN should restore 100, got %0d", score); errors = errors + 1; end
        rst = 1; @(negedge clk); rst = 0;
        if (score != 0 || best != 3500) begin $display("FAIL R-34 CPU_RESET must keep the best (%0d)", best); errors = errors + 1; end
        if (errors == 0) $display("PASS tb_score_unit");
        $finish;
    end
endmodule

// tb_railflow_top.v -- whole game, SIM_FAST: MENU -> RULES -> start level 1 -> an auto-player turns the point for
// each train with BTNC -> END. Checks R-01 (start), R-22 (score goes up), R-11/R-31 (points steer), R-26 (END reached).
`timescale 1ns/1ps
`include "railflow_pkg.vh"
module tb_railflow_top;
    reg clk = 0;
    always #5 clk = ~clk;
    reg cpu_resetn = 0;
    reg btnc = 0, btnu = 0, btnd = 0, btnl = 0, btnr = 0, sw15 = 1;     // SW15 on: double speed
    wire [3:0] vga_r, vga_g, vga_b; wire vga_hs, vga_vs; wire [7:0] an; wire ca, cb, cc, cd, ce, cf, cg, dp;
    railflow_top #(.SIM_FAST(1)) dut (
        .CLK100MHZ(clk), .CPU_RESETN(cpu_resetn), .BTNC(btnc), .BTNU(btnu), .BTND(btnd), .BTNL(btnl), .BTNR(btnr),
        .SW15(sw15), .SW14(1'b0), .VGA_R(vga_r), .VGA_G(vga_g), .VGA_B(vga_b), .VGA_HS(vga_hs), .VGA_VS(vga_vs),
        .AN(an), .CA(ca), .CB(cb), .CC(cc), .CD(cd), .CE(ce), .CF(cf), .CG(cg), .DP(dp));
    integer errors = 0, oks = 0, bads = 0, crashes = 0, presses = 0, k, best, bx, cyc;
    reg want;
    wire [5:0]  act = dut.trn_active;
    wire [59:0] tx  = dut.trn_x;
    wire [53:0] ty  = dut.trn_y;
    wire [17:0] tds = dut.trn_dst;
    wire [15:0] pts = dut.point_state;
    always @(posedge clk) begin
        if (dut.u_event_detect.arrive_ok_p) oks = oks + 1;
        if (dut.u_event_detect.arrive_bad_p) bads = bads + 1;
        if (dut.u_event_detect.crash_p) crashes = crashes + 1;
    end
    initial begin
        repeat (5) @(negedge clk); cpu_resetn = 1;
        repeat (100) @(negedge clk);
        if (dut.state != `ST_MENU) begin $display("FAIL not in MENU after reset"); errors = errors + 1; end
        btnc = 1; repeat (40) @(negedge clk); btnc = 0; repeat (40) @(negedge clk);
        if (dut.state != `ST_RULES) begin $display("FAIL R-37 level 1 should show the rules first (state %0d)", dut.state); errors = errors + 1; end
        btnc = 1; repeat (40) @(negedge clk); btnc = 0; repeat (40) @(negedge clk);
        if (dut.state != `ST_PLAY || dut.level != 0) begin $display("FAIL R-01 BTNC did not start level 1 (state %0d)", dut.state); errors = errors + 1; end
        cyc = 0;
        while (dut.state != `ST_END && cyc < 8000) begin
            // the train on row 6 closest to the point (x < 256) decides where the point should be
            best = 99; bx = 0;   // no negative numbers: keeps the tb simulator-neutral
            for (k = 0; k < 6; k = k + 1)
                if (act[k] && ty[k*9 +: 9] == 272 && tx[k*10 +: 10] < 256 && tx[k*10 +: 10] > bx) begin
                    best = k; bx = tx[k*10 +: 10];
                end
            if (best != 99) begin
                want = (tds[best*3 +: 3] == 1);
                if (pts[0] != want) begin
                    btnc = 1; repeat (40) @(negedge clk); btnc = 0; presses = presses + 1;   // BTNC switches the point
                end
            end
            repeat (400) @(negedge clk);
            cyc = cyc + 1;
        end
        $display("game over after %0d checks: %0d ok, %0d wrong, %0d crash, %0d point presses, hearts %0d, score %0d",
                 cyc, oks, bads, crashes, presses, dut.hearts, dut.score);
        if (dut.state != `ST_END) begin $display("FAIL R-26 never reached END"); errors = errors + 1; end
        if (oks != 6 || bads != 0 || crashes != 0) begin $display("FAIL auto-player should deliver all 6 trains"); errors = errors + 1; end
        repeat (100) @(negedge clk);
        if (dut.best != dut.score) begin $display("FAIL R-34 best %0d should equal the END score %0d", dut.best, dut.score); errors = errors + 1; end
        if (dut.score < 600) begin $display("FAIL R-22 score %0d", dut.score); errors = errors + 1; end
        if (errors == 0) $display("PASS tb_railflow_top");
        $finish;
    end
endmodule

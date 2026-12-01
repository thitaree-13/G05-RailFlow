// tb_level_rom.v -- R-27: level data reads back as built by tools/build_levels.py
`timescale 1ns/1ps
`include "railflow_pkg.vh"
module tb_level_rom;
    reg clk = 0;
    always #5 clk = ~clk;
    reg [2:0] level = 0;
    reg [4:0] ac = 0, bc = 0;
    reg [3:0] ar = 0, br = 0, ci = 0;
    wire [11:0] at, bt;
    wire [16:0] item;
    wire [43:0] ent;
    wire [7:0] htime;
    wire [4:0] htr;
    wire [3:0] hgap, hctl;
    wire [2:0] hstn;
    wire [1:0] hent;
    wire hg, hx;
    level_rom dut (.clk(clk), .level(level), .ra_col(ac), .ra_row(ar), .ra_tile(at), .rb_col(bc), .rb_row(br),
                   .rb_tile(bt), .ctl_idx(ci), .ctl_item(item), .ent_info(ent), .hdr_time(htime),
                   .hdr_trains(htr), .hdr_gap(hgap), .hdr_n_stn(hstn), .hdr_n_ent(hent), .hdr_gated(hg),
                   .hdr_express(hx), .hdr_n_ctl(hctl));
    integer errors = 0;
    initial begin
        // level 1 (index 0): both ports at once, 1 clock latency
        level = 0; ac = 0; ar = 6; bc = 8; br = 6;
        @(negedge clk);
        if (at != 12'h940) begin $display("FAIL entry tile %h (want 940)", at); errors = errors + 1; end
        if (bt != 12'h8C0) begin $display("FAIL point tile %h (want 8c0)", bt); errors = errors + 1; end
        ac = 19; ar = 6; bc = 8; br = 2;
        @(negedge clk);
        if (at != 12'hAC0) begin $display("FAIL station tile %h (want ac0)", at); errors = errors + 1; end
        if (bt != 12'h500) begin $display("FAIL curve tile %h (want 500)", bt); errors = errors + 1; end
        ac = 3; ar = 0; bc = 5; br = 5;
        @(negedge clk);
        if (at != 12'h001 || bt != 12'h000) begin $display("FAIL tree/empty tiles %h %h", at, bt); errors = errors + 1; end
        if (htime != 40 || htr != 6 || hgap != 8 || hstn != 2 || hent != 0 || hg != 0 || hx != 0 || hctl != 1) begin
            $display("FAIL L1 header %0d %0d %0d %0d %0d %0d %0d %0d", htime, htr, hgap, hstn, hent, hg, hx, hctl); errors = errors + 1; end
        if (ent[10:0] != 11'd25) begin $display("FAIL L1 entry 0 = %0d (want 25)", ent[10:0]); errors = errors + 1; end
        if (item != 17'h18086) begin $display("FAIL L1 control 0 = %h (want 18086: trunk W, point 0 at (8,6))", item); errors = errors + 1; end
        // level 4 (index 3): merge tile and header
        level = 3; ac = 11; ar = 3;
        @(negedge clk);
        if (at != 12'h84F) begin $display("FAIL L4 merge tile %h (want 84f)", at); errors = errors + 1; end
        if (htime != 70 || htr != 12 || hgap != 8 || hstn != 4 || hent != 1 || hg != 1 || hctl != 7) begin
            $display("FAIL L4 header"); errors = errors + 1; end
        level = 6;
        @(negedge clk);
        if (htime != 120 || hgap != 8 || hg != 1 || hx != 1 || hent != 2 || hstn != 5) begin $display("FAIL L7 header"); errors = errors + 1; end
        if (errors == 0) $display("PASS tb_level_rom");
        $finish;
    end
endmodule

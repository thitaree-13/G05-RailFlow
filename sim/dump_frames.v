// tb_frames.v -- draws one whole 640x480 frame from renderer + hud_draw + level_rom into a text file
// (not a PASS/FAIL test, so it is not named tb_*.v and run_all.sh skips it)
// Run with -D FRAME=0 (PLAY, level 4, 3 trains), 1 (PAUSE pop-up), 2 (MENU), 3 (END),
// 4 (PLAY, frame counter at 16: blink phase of the selected point), 5 (END after level 7: ALL CLEAR),
// 6 (END: TRY AGAIN), 7 (RULES before level 1)
// Output: frame.hex, one 12-bit RGB pixel per line, row by row (sampled after the output register,
// so pixels are already aligned; the extra last line is ignored by tools/frame2png.py).
`timescale 1ns/1ps
`include "railflow_pkg.vh"
`ifndef FRAME
`define FRAME 0
`endif
module tb_frames;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst = 1, pix_ce = 0;
    reg [9:0] hc = 0, vc = 0;
    reg [2:0] state = (`FRAME == 7) ? `ST_RULES : (`FRAME == 0 || `FRAME == 4) ? `ST_PLAY : (`FRAME == 1) ? `ST_PAUSE : (`FRAME == 2) ? `ST_MENU : `ST_END;
    wire [2:0] level = (`FRAME == 7) ? 3'd0 : (`FRAME == 2) ? 3'd4 : (`FRAME == 5) ? 3'd6 : 3'd3;
    wire [4:0] ra_col; wire [3:0] ra_row; wire [11:0] ra_tile, rb_tile;
    wire [16:0] item; wire [43:0] ent;
    wire [7:0] h_time; wire [4:0] h_tr; wire [3:0] h_gap, h_ctl; wire [2:0] h_stn; wire [1:0] h_ent; wire h_g, h_x;
    level_rom rom (.clk(clk), .level(level), .ra_col(ra_col), .ra_row(ra_row), .ra_tile(ra_tile), .rb_col(5'd0),
                   .rb_row(4'd0), .rb_tile(rb_tile), .ctl_idx(4'd0), .ctl_item(item), .ent_info(ent),
                   .hdr_time(h_time), .hdr_trains(h_tr), .hdr_gap(h_gap), .hdr_n_stn(h_stn), .hdr_n_ent(h_ent),
                   .hdr_gated(h_g), .hdr_express(h_x), .hdr_n_ctl(h_ctl));
    // three trains on level 4: loco E on row 3 to station 1, express E on row 9 to station 3, loco S on col 9
    wire [5:0]  act = 6'b000111;
    wire [5:0]  wt  = 6'b000000;
    wire [5:0]  ex  = 6'b000010;
    wire [59:0] tx  = {30'd0, 10'd304, 10'd250, 10'd120};
    wire [53:0] ty  = {27'd0, 9'd290, 9'd368, 9'd176};
    wire [11:0] td  = {6'd0, 2'd2, 2'd1, 2'd1};
    wire [17:0] dst = {9'd0, 3'd2, 3'd3, 3'd1};
    wire hud_on, hud_dim; wire [11:0] hud_rgb;
    hud_draw hud (.clk(clk), .rst(rst), .pix_ce(pix_ce), .hcount(hc), .vcount(vc), .state(state), .level(level),
                  .time_left(8'd73), .hearts(2'd2), .cd_num(2'd3), .end_win(`FRAME != 6), .trains_left(5'd9),
                  .next_info({1'b1, 2'd1, 3'd2, 1'b0, 1'b1, 2'd0, 3'd0, 1'b1}),
                  .score_bcd(32'h00012345), .best_bcd(32'h00098760),
                  .end_retry(`FRAME == 6), .bad_count(2'd1), .sw_fast(`FRAME == 0),
                  .hud_on(hud_on), .hud_dim(hud_dim), .hud_rgb(hud_rgb));
    wire [3:0] r, g, b; wire hs, vs;
    renderer ren (.clk(clk), .rst(rst), .pix_ce(pix_ce), .hcount(hc), .vcount(vc), .video_on(1'b1), .hsync(1'b1),
                  .vsync(1'b1), .state(state), .ra_tile(ra_tile), .ra_col(ra_col), .ra_row(ra_row),
                  .trn_active(act), .trn_wait(wt), .trn_exp(ex), .trn_x(tx), .trn_y(ty), .trn_dir(td),
                  .trn_dst(dst), .cur_col(5'd6), .cur_row(4'd3), .cur_pt(1'b1), .cur_live(`D_S), .point_state(16'h0005),
                  .hud_on(hud_on), .hud_dim(hud_dim), .hud_rgb(hud_rgb),
                  .vga_r(r), .vga_g(g), .vga_b(b), .vga_hs(hs), .vga_vs(vs));
    integer f, x, y;
    initial begin
        f = $fopen("frame.hex", "w");
        repeat (3) @(negedge clk); rst = 0;
        if (`FRAME == 4)                      // advance the renderer frame counter to 16
            repeat (16) begin
                hc = 0; vc = 0;
                @(negedge clk); @(negedge clk); @(negedge clk);
                pix_ce = 1; @(negedge clk); pix_ce = 0;
            end
        for (y = 0; y < 480; y = y + 1)
            for (x = 0; x < 641; x = x + 1) begin
                if (x < 640) begin hc = x; vc = y; end
                else begin hc = 0; vc = y + 1; end
                @(negedge clk); @(negedge clk); @(negedge clk);
                pix_ce = 1; @(negedge clk); pix_ce = 0;
                if (x > 0 || y == 0) $fwrite(f, "%h\n", {r, g, b});
            end
        $fclose(f);
        $finish;
    end
endmodule

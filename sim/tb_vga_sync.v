// tb_vga_sync.v -- R-10: 640x480@60 timing; frame_ce / vblank2_ce once per frame
`timescale 1ns/1ps
`include "railflow_pkg.vh"
module tb_vga_sync;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst = 1;
    wire pix_ce, video_on, hsync, vsync, frame_ce, vblank2_ce;
    wire [9:0] hcount, vcount;
    vga_sync dut (.clk(clk), .rst(rst), .pix_ce(pix_ce), .hcount(hcount), .vcount(vcount),
                  .video_on(video_on), .hsync(hsync), .vsync(vsync), .frame_ce(frame_ce), .vblank2_ce(vblank2_ce));
    // small screen copy to check frame-level pulses quickly
    wire s_pix, s_on, s_hs, s_vs, s_fce, s_v2;
    wire [9:0] s_h, s_v;
    vga_sync #(.H_ACTIVE(8), .H_FP(1), .H_SYNC(1), .H_BP(1), .V_ACTIVE(4), .V_FP(2), .V_SYNC(1), .V_BP(20)) small (
        .clk(clk), .rst(rst), .pix_ce(s_pix), .hcount(s_h), .vcount(s_v), .video_on(s_on), .hsync(s_hs),
        .vsync(s_vs), .frame_ce(s_fce), .vblank2_ce(s_v2));

    integer errors = 0, ce = 0, hs_low = 0, pix = 0, k, fces = 0, v2s = 0, vis = 0;
    initial begin
        repeat (2) @(negedge clk);
        rst = 0;
        // two full lines: 2 x 800 pixels x 4 clocks
        for (k = 0; k < 6400; k = k + 1) begin
            @(negedge clk);
            if (pix_ce) begin
                pix = pix + 1;
                if (!hsync) hs_low = hs_low + 1;
                if (video_on) vis = vis + 1;
            end
        end
        if (pix != 1600) begin $display("FAIL pix_ce should be 1 in 4 clocks (%0d)", pix); errors = errors + 1; end
        if (hs_low != 192) begin $display("FAIL R-10 hsync low %0d pixels in 2 lines (want 192)", hs_low); errors = errors + 1; end
        if (vis != 1280) begin $display("FAIL R-10 visible pixels %0d in 2 lines (want 1280)", vis); errors = errors + 1; end
        if (vcount != 2) begin $display("FAIL vcount %0d after 2 lines", vcount); errors = errors + 1; end
        // small screen: 11 x 27 pixels per frame; run 3 frames
        for (k = 0; k < 3 * 11 * 27 * 4; k = k + 1) begin
            @(negedge clk);
            if (s_fce) begin
                fces = fces + 1;
                if (s_v != 3 || s_h != 10) begin $display("FAIL frame_ce at line %0d pixel %0d", s_v, s_h); errors = errors + 1; end
            end
            if (s_v2) begin
                v2s = v2s + 1;
                if (s_v != 23) begin $display("FAIL vblank2_ce at line %0d", s_v); errors = errors + 1; end
            end
        end
        if (fces < 2 || fces > 3 || v2s < 2 || v2s > 3) begin $display("FAIL frame pulses %0d / %0d in 3 frames", fces, v2s); errors = errors + 1; end
        if (errors == 0) $display("PASS tb_vga_sync");
        $finish;
    end
endmodule

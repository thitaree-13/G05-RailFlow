// tb_event_detect.v -- R-22..R-24: crash distance, arrivals, all_done
`timescale 1ns/1ps
`include "railflow_pkg.vh"
module tb_event_detect;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst = 1, step = 0, load = 0;
    reg [5:0] act = 0, arr = 0;
    reg [59:0] tx = 0;
    reg [53:0] ty = 0;
    reg [17:0] dst = 0, stn = 0;
    reg [4:0] left = 3;
    wire [5:0] kill;
    wire crash, ok, bad, done;
    event_detect dut (.clk(clk), .rst(rst), .step_ce(step), .lvl_load_p(load), .trn_active(act), .trn_x(tx),
                      .trn_y(ty), .trn_dst(dst), .trn_arrive(arr), .trn_stn(stn), .trains_left(left),
                      .kill_mask(kill), .crash_p(crash), .arrive_ok_p(ok), .arrive_bad_p(bad), .all_done(done));
    integer errors = 0, crashes = 0, oks = 0, bads = 0;
    always @(posedge clk) begin
        if (crash) crashes = crashes + 1;
        if (ok) oks = oks + 1;
        if (bad) bads = bads + 1;
    end
    initial begin
        @(negedge clk); rst = 0;
        // trains 0 and 1: 31 px apart in x -> crash
        act = 6'b000011;
        tx[9:0] = 100; ty[8:0] = 200; tx[19:10] = 131; ty[17:9] = 200;
        step = 1; @(negedge clk); step = 0; repeat (3) @(negedge clk);
        if (crashes != 1 || kill != 6'b000011) begin $display("FAIL R-24 31 px apart should crash (%0d, %b)", crashes, kill); errors = errors + 1; end
        // 32 px apart -> no crash
        tx[19:10] = 132;
        step = 1; @(negedge clk); step = 0; repeat (3) @(negedge clk);
        if (crashes != 1 || kill != 0) begin $display("FAIL R-24 32 px apart must not crash"); errors = errors + 1; end
        // two pairs in one step -> one crash_p
        act = 6'b001111;
        tx[19:10] = 110; tx[29:20] = 400; ty[26:18] = 300; tx[39:30] = 400; ty[35:27] = 320;
        step = 1; @(negedge clk); step = 0; repeat (3) @(negedge clk);
        if (crashes != 2 || kill != 6'b001111) begin $display("FAIL two crashes in one step: %0d pulses, kill %b", crashes, kill); errors = errors + 1; end
        // R-22/R-23 arrivals: 3 trains at stations, 2 right and 1 wrong, all in one step
        act = 6'b111000; arr = 6'b111000;
        tx[39:30] = 600; ty[35:27] = 100; tx[49:40] = 600; ty[44:36] = 200; tx[59:50] = 600; ty[53:45] = 300;
        dst[11:9] = 1; stn[11:9] = 1; dst[14:12] = 2; stn[14:12] = 2; dst[17:15] = 0; stn[17:15] = 3;
        step = 1; @(negedge clk); step = 0; repeat (8) @(negedge clk);
        if (oks != 2 || bads != 1 || kill != 6'b111000) begin $display("FAIL R-22/23 arrivals ok %0d bad %0d kill %b", oks, bads, kill); errors = errors + 1; end
        // all_done
        act = 0; arr = 0;
        @(negedge clk);
        if (done) begin $display("FAIL all_done with trains still to spawn"); errors = errors + 1; end
        left = 0; @(negedge clk);
        if (!done) begin $display("FAIL all_done should be 1"); errors = errors + 1; end
        if (errors == 0) $display("PASS tb_event_detect");
        $finish;
    end
endmodule

// tb_train_ctrl.v -- R-11 (trains follow the track), R-32 (wait at a gated entry)
// Uses the real level 1 map: entry (0,6) -> point (8,6) -> station 0 (19,6) or,
// with the point turned, up column 8 to station 1 (19,2).
`timescale 1ns/1ps
`include "railflow_pkg.vh"
module tb_train_ctrl;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst = 1, step = 0, load = 0, req = 0, sexp = 0, gated = 0;
    reg [1:0] sent = 0;
    reg [2:0] sdst = 0;
    reg [15:0] pts = 0;
    reg [3:0] gate = 0;
    reg [5:0] kill = 0;
    wire [4:0] rbc;
    wire [3:0] rbr;
    wire [11:0] rbt, rat;
    wire [43:0] ent;
    wire [16:0] item;
    wire [7:0] h_time; wire [4:0] h_tr; wire [3:0] h_gap, h_ctl; wire [2:0] h_stn; wire [1:0] h_ent; wire h_g, h_x;
    wire ack;
    wire [5:0] act, wt, ex, arr;
    wire [59:0] tx; wire [53:0] ty; wire [11:0] td; wire [17:0] tdst, tstn;
    level_rom rom (.clk(clk), .level(3'd0), .ra_col(5'd0), .ra_row(4'd0), .ra_tile(rat), .rb_col(rbc), .rb_row(rbr),
                   .rb_tile(rbt), .ctl_idx(4'd0), .ctl_item(item), .ent_info(ent), .hdr_time(h_time),
                   .hdr_trains(h_tr), .hdr_gap(h_gap), .hdr_n_stn(h_stn), .hdr_n_ent(h_ent), .hdr_gated(h_g),
                   .hdr_express(h_x), .hdr_n_ctl(h_ctl));
    train_ctrl dut (.clk(clk), .rst(rst), .step_ce(step), .lvl_load_p(load), .spawn_req(req), .spawn_ent(sent),
                    .spawn_dst(sdst), .spawn_exp(sexp), .ent_info(ent), .rb_tile(rbt), .point_state(pts),
                    .gate_release_p(gate), .hdr_gated(gated), .kill_mask(kill), .rb_col(rbc), .rb_row(rbr),
                    .spawn_ack(ack), .trn_active(act), .trn_wait(wt), .trn_exp(ex), .trn_x(tx), .trn_y(ty),
                    .trn_dir(td), .trn_dst(tdst), .trn_arrive(arr), .trn_stn(tstn));
    integer errors = 0, n, acks = 0, t;
    always @(posedge clk) if (ack) acks = acks + 1;
    initial begin
        @(negedge clk); rst = 0;
        for (t = 0; t < 3; t = t + 1) begin
            // t = 0: point straight; t = 1: point turned; t = 2: express, straight
            load = 1; @(negedge clk); load = 0;
            pts = (t == 1) ? 16'd1 : 16'd0;
            sexp = (t == 2);
            req = 1; sdst = t; acks = 0;
            step = 1; @(negedge clk); step = 0;
            repeat (30) @(negedge clk);
            req = 0;
            if (acks != 1 || act[0] != 1 || tx[9:0] != (sexp ? 18 : 17) || ty[8:0] != 272) begin   // spawned and moved once
                $display("FAIL spawn: ack %0d act %b at (%0d,%0d)", acks, act, tx[9:0], ty[8:0]); errors = errors + 1; end
            n = 0;
            while (!arr[0] && n < 1500) begin
                step = 1; @(negedge clk); step = 0;
                repeat (30) @(negedge clk);
                n = n + 1;
            end
            if (t != 1 && (!arr[0] || tstn[2:0] != 0 || tx[9:0] != 624 || ty[8:0] != 272)) begin
                $display("FAIL R-11 run %0d: arrive %b station %0d at (%0d,%0d) after %0d steps", t, arr[0], tstn[2:0], tx[9:0], ty[8:0], n); errors = errors + 1; end
            if (t == 1 && (!arr[0] || tstn[2:0] != 1 || tx[9:0] != 624 || ty[8:0] != 144)) begin
                $display("FAIL R-11 turned point: arrive %b station %0d at (%0d,%0d)", arr[0], tstn[2:0], tx[9:0], ty[8:0]); errors = errors + 1; end
            if (t == 0 && n != 608) begin $display("FAIL normal speed: %0d steps for 608 px", n); errors = errors + 1; end
            if (t == 2 && n != 304) begin $display("FAIL express speed: %0d steps for 608 px", n); errors = errors + 1; end
        end

        // R-32 gated entry: train waits, BTNU releases it; second train can't spawn on top
        load = 1; @(negedge clk); load = 0;
        gated = 1; sexp = 0; req = 1; acks = 0;
        step = 1; @(negedge clk); step = 0; repeat (30) @(negedge clk);
        for (n = 0; n < 50; n = n + 1) begin step = 1; @(negedge clk); step = 0; repeat (30) @(negedge clk); end
        if (!wt[0] || tx[9:0] != 16) begin $display("FAIL R-32 gated train moved without release"); errors = errors + 1; end
        if (acks != 1) begin $display("FAIL second train spawned on an occupied entry (%0d acks)", acks); errors = errors + 1; end
        req = 0;
        gate = 4'b0001; @(negedge clk); gate = 0;
        for (n = 0; n < 10; n = n + 1) begin step = 1; @(negedge clk); step = 0; repeat (30) @(negedge clk); end
        if (wt[0] || tx[9:0] != 26) begin $display("FAIL R-32 released train at x %0d (want 26)", tx[9:0]); errors = errors + 1; end

        // kill_mask removes the train
        kill = 6'b000001;
        step = 1; @(negedge clk); step = 0; repeat (30) @(negedge clk);
        kill = 0;
        if (act[0]) begin $display("FAIL kill_mask did not remove the train"); errors = errors + 1; end

        if (errors == 0) $display("PASS tb_train_ctrl");
        $finish;
    end
endmodule

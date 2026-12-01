// tb_spawner.v -- R-15, R-16, R-20, R-21: random but legal trains, queue, counters
`timescale 1ns/1ps
`include "railflow_pkg.vh"
module tb_spawner;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst = 1, step = 0, load = 0, ack = 0, hexp = 1;
    reg [4:0] htr = 20;
    reg [3:0] hgap = 1;
    reg [2:0] hstn = 3;
    reg [1:0] hent = 1;
    wire req, sexp;
    wire [1:0] sent;
    wire [2:0] sdst;
    wire [4:0] left;
    wire [13:0] nxt;
    spawner dut (.clk(clk), .rst(rst), .step_ce(step), .lvl_load_p(load), .hdr_trains(htr), .hdr_gap(hgap),
                 .hdr_n_stn(hstn), .hdr_n_ent(hent), .hdr_express(hexp), .ent_info(44'd0), .spawn_ack(ack),
                 .spawn_req(req), .spawn_ent(sent), .spawn_dst(sdst), .spawn_exp(sexp), .trains_left(left),
                 .next_info(nxt));
    integer errors = 0, run, n, k, steps, gapmin, gaps, exps;
    reg [5:0] seq1 [0:19];
    reg [5:0] want;
    integer same;
    initial begin
        @(negedge clk); rst = 0;
        for (run = 0; run < 2; run = run + 1) begin
            repeat (37 + run * 101) @(negedge clk);     // start at a different moment each run
            load = 1; @(negedge clk); load = 0; @(negedge clk);
            if (left != 20) begin $display("FAIL R-15 trains_left after load = %0d", left); errors = errors + 1; end
            n = 0; steps = 0; gapmin = 999; gaps = 0; exps = 0; same = 0;
            while (n < 20 && steps < 2000) begin
                step = 1; @(negedge clk); step = 0;
                repeat (4) @(negedge clk);
                steps = steps + 1; gaps = gaps + 1;
                if (req) begin
                    if (nxt[6] != 1 || nxt[5:0] != {sent, sdst, sexp}) begin $display("FAIL R-16 next_info[0] is not the train leaving"); errors = errors + 1; end
                    if (sent > hent || sdst >= hstn) begin $display("FAIL R-21 illegal train ent %0d dst %0d", sent, sdst); errors = errors + 1; end
                    if (n > 0 && gaps < gapmin) gapmin = gaps;
                    if (run == 0) seq1[n] = {sent, sdst, sexp};
                    else if (seq1[n] == {sent, sdst, sexp}) same = same + 1;
                    if (sexp) exps = exps + 1;
                    want = nxt[12:7];
                    ack = 1; @(negedge clk); ack = 0; @(negedge clk);
                    n = n + 1; gaps = 0;
                    if (left != 20 - n) begin $display("FAIL R-15 trains_left %0d after %0d trains", left, n); errors = errors + 1; end
                    if (n < 20 && nxt[5:0] != want) begin $display("FAIL R-16 queue did not shift"); errors = errors + 1; end
                end
            end
            if (n != 20) begin $display("FAIL only %0d of 20 trains left the spawner", n); errors = errors + 1; end
            if (gapmin < 30) begin $display("FAIL gap between trains %0d steps (want 30)", gapmin); errors = errors + 1; end
            if (nxt[6] != 0 || req) begin $display("FAIL queue should be empty at the end"); errors = errors + 1; end
            if (exps == 0) begin $display("FAIL no express train in 20 with express on"); errors = errors + 1; end
        end
        if (same > 12) begin $display("FAIL R-20 two games gave nearly the same order (%0d of 20 equal)", same); errors = errors + 1; end
        if (errors == 0) $display("PASS tb_spawner");
        $finish;
    end
endmodule

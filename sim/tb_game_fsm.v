// tb_game_fsm.v -- R-01..R-07, R-09, R-14, R-24..R-29, R-35, R-37 and event priority
`timescale 1ns/1ps
`include "railflow_pkg.vh"
module tb_game_fsm;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst = 1;
    reg [4:0] btn = 0;
    reg sw = 0, sp = 0, fce = 0, v2 = 0, crash = 0, done = 0, badp = 0;
    reg [7:0] htime = 5;
    wire [2:0] state, level;
    wire load, step, win, clr, newg, retry, rest;
    wire [1:0] badc;
    wire [7:0] tl;
    wire [1:0] hp, cd;
    game_fsm dut (.clk(clk), .rst(rst), .btn_p(btn), .sw_fast(sw), .sw_pause(sp), .frame_ce(fce), .vblank2_ce(v2),
                  .crash_p(crash), .arrive_bad_p(badp), .all_done(done), .hdr_time(htime), .state(state), .level(level),
                  .lvl_load_p(load), .step_ce(step), .time_left(tl), .hearts(hp), .cd_num(cd),
                  .end_win(win), .end_retry(retry), .clear_p(clr), .new_game_p(newg),
                  .restore_p(rest), .bad_count(badc));

    integer errors = 0, steps = 0, loads = 0, clears = 0, news = 0, rests = 0, k;
    // count pulses on every clock
    always @(posedge clk) begin
        if (step) steps = steps + 1;
        if (load) loads = loads + 1;
        if (clr)  clears = clears + 1;
        if (newg) news = news + 1;
        if (rest) rests = rests + 1;
    end

    initial begin
        @(negedge clk); rst = 0; @(negedge clk);
        if (state != `ST_MENU || level != 0 || hp != 3) begin $display("FAIL reset state"); errors = errors + 1; end

        // R-01 level select with limits
        btn = 5'b00010; @(negedge clk); btn = 0; @(negedge clk);
        if (level != 0) begin $display("FAIL R-01 BTNL below level 1"); errors = errors + 1; end
        for (k = 0; k < 9; k = k + 1) begin btn = 5'b00001; @(negedge clk); btn = 0; @(negedge clk); end
        if (level != 6) begin $display("FAIL R-01 BTNR should stop at level 7 (got %0d)", level + 1); errors = errors + 1; end
        btn = 5'b00010; @(negedge clk); btn = 0; @(negedge clk);
        if (level != 5) begin $display("FAIL R-01 BTNL"); errors = errors + 1; end

        // R-02 start
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk);
        if (state != `ST_PLAY || loads != 1 || tl != 5) begin $display("FAIL R-02 start: state %0d loads %0d time %0d", state, loads, tl); errors = errors + 1; end

        // R-03 no level change while playing
        btn = 5'b00001; @(negedge clk); btn = 0; @(negedge clk);
        if (level != 5) begin $display("FAIL R-03 level changed in PLAY"); errors = errors + 1; end

        // R-14 one step per frame, time -1 every 60 frames
        steps = 0;
        for (k = 0; k < 59; k = k + 1) begin fce = 1; @(negedge clk); fce = 0; v2 = 1; @(negedge clk); v2 = 0; @(negedge clk); end
        if (tl != 5) begin $display("FAIL R-14 time changed before 60 steps"); errors = errors + 1; end
        fce = 1; @(negedge clk); fce = 0; v2 = 1; @(negedge clk); v2 = 0; @(negedge clk);
        if (steps != 60 || tl != 4) begin $display("FAIL R-14 60 frames: %0d steps, time %0d", steps, tl); errors = errors + 1; end

        // R-06 speed x2: 2 steps per frame, time -1 every 30 frames
        sw = 1; steps = 0;
        for (k = 0; k < 30; k = k + 1) begin fce = 1; @(negedge clk); fce = 0; v2 = 1; @(negedge clk); v2 = 0; @(negedge clk); end
        if (steps != 60 || tl != 3) begin $display("FAIL R-06 fast: %0d steps, time %0d", steps, tl); errors = errors + 1; end
        sw = 0;

        // BTNC in PLAY belongs to the points now: it must not pause
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk);
        if (state != `ST_PLAY) begin $display("FAIL BTNC must not pause any more"); errors = errors + 1; end

        // R-04 SW14 up pauses the game
        sp = 1; @(negedge clk); @(negedge clk);
        if (state != `ST_PAUSE) begin $display("FAIL R-04 SW14 up should pause"); errors = errors + 1; end
        steps = 0;
        for (k = 0; k < 100; k = k + 1) begin fce = 1; @(negedge clk); fce = 0; @(negedge clk); end
        if (steps != 0 || tl != 3) begin $display("FAIL R-04 game moved while paused"); errors = errors + 1; end

        // R-05 SW14 down: 3-2-1, 60 frames each, then PLAY; SW14 up again during 3-2-1 goes back to PAUSE
        sp = 0; @(negedge clk); @(negedge clk);
        if (state != `ST_COUNT || cd != 3) begin $display("FAIL R-05 countdown should start at 3"); errors = errors + 1; end
        for (k = 0; k < 30; k = k + 1) begin fce = 1; @(negedge clk); fce = 0; @(negedge clk); end
        sp = 1; @(negedge clk); @(negedge clk);
        if (state != `ST_PAUSE) begin $display("FAIL SW14 up during countdown should pause again"); errors = errors + 1; end
        sp = 0; @(negedge clk); @(negedge clk);
        if (state != `ST_COUNT || cd != 3) begin $display("FAIL R-05 countdown should restart at 3"); errors = errors + 1; end
        for (k = 0; k < 60; k = k + 1) begin fce = 1; @(negedge clk); fce = 0; @(negedge clk); end
        if (cd != 2) begin $display("FAIL R-05 countdown 2 after 60 frames (%0d)", cd); errors = errors + 1; end
        for (k = 0; k < 119; k = k + 1) begin fce = 1; @(negedge clk); fce = 0; @(negedge clk); end
        if (state != `ST_COUNT || cd != 1) begin $display("FAIL R-05 still counting at frame 179"); errors = errors + 1; end
        fce = 1; @(negedge clk); fce = 0; @(negedge clk);
        if (state != `ST_PLAY || steps != 0) begin $display("FAIL R-05 PLAY after 180 frames, no steps before"); errors = errors + 1; end

        // R-24/R-28 crash costs a heart, game goes on
        crash = 1; @(negedge clk); crash = 0; @(negedge clk);
        if (hp != 2 || state != `ST_PLAY) begin $display("FAIL R-24 crash: hearts %0d state %0d", hp, state); errors = errors + 1; end

        // R-26/R-09 all done -> CLEAR (checked on a step)
        done = 1; @(negedge clk);
        if (state != `ST_PLAY) begin $display("FAIL all_done must wait for a step"); errors = errors + 1; end
        fce = 1; @(negedge clk); fce = 0; done = 0; @(negedge clk);
        if (state != `ST_END || !win || clears != 1) begin $display("FAIL R-09 clear: state %0d win %0d", state, win); errors = errors + 1; end
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk);
        if (state != `ST_MENU || level != 6) begin $display("FAIL END->MENU should preselect next level (%0d)", level + 1); errors = errors + 1; end

        // R-29 hearts carry over to the next level
        htime = 1;
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk);
        if (hp != 2 || news != 0) begin $display("FAIL R-29 hearts reset between levels"); errors = errors + 1; end

        // R-25 time out with hearts left -> -1 heart, TRY AGAIN, score restore; BTNC replays the same level
        for (k = 0; k < 61; k = k + 1) begin fce = 1; @(negedge clk); fce = 0; @(negedge clk); end
        if (state != `ST_END || win || !retry || hp != 1 || rests != 1) begin
            $display("FAIL R-25 time out: state %0d win %0d retry %0d hearts %0d restores %0d", state, win, retry, hp, rests); errors = errors + 1; end
        k = loads;
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk);
        if (state != `ST_PLAY || level != 6 || loads != k + 1 || tl != 1) begin $display("FAIL TRY AGAIN should replay level 7"); errors = errors + 1; end

        // R-25/R-28 time out with the last heart -> GAME OVER
        for (k = 0; k < 61; k = k + 1) begin fce = 1; @(negedge clk); fce = 0; @(negedge clk); end
        if (state != `ST_END || win || retry || hp != 0) begin $display("FAIL time out with last heart should be GAME OVER"); errors = errors + 1; end
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk);
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk);
        if (hp != 3 || news != 1 || level != 6) begin $display("FAIL new game after GAME OVER: hearts %0d new %0d", hp, news); errors = errors + 1; end

        // R-35 every 3rd wrong station costs a heart
        htime = 50;
        badp = 1; @(negedge clk); badp = 0; @(negedge clk);
        badp = 1; @(negedge clk); badp = 0; @(negedge clk);
        if (hp != 3 || badc != 2) begin $display("FAIL R-35 two wrong: hearts %0d marks %0d", hp, badc); errors = errors + 1; end
        badp = 1; @(negedge clk); badp = 0; @(negedge clk);
        if (hp != 2 || badc != 0) begin $display("FAIL R-35 third wrong should cost a heart: hearts %0d marks %0d", hp, badc); errors = errors + 1; end
        badp = 1; crash = 1; @(negedge clk); badp = 0; crash = 0; @(negedge clk);
        if (hp != 1 || badc != 1) begin $display("FAIL crash costs a heart, 1 wrong mark: hearts %0d marks %0d", hp, badc); errors = errors + 1; end

        // R-28 last heart: crash beats the clear in the same clock
        done = 1; crash = 1; fce = 1; @(negedge clk); crash = 0; done = 0; fce = 0; @(negedge clk);
        if (state != `ST_END || win || retry || hp != 0) begin $display("FAIL R-28 crash with last heart must be GAME OVER"); errors = errors + 1; end
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk);
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk);
        if (hp != 3 || badc != 0) begin $display("FAIL new run should have 3 hearts and no marks"); errors = errors + 1; end

        // no pass mark: a level that ends with wrong trains is still a CLEAR (level 7 -> ALL CLEAR),
        // then the run is over: MENU back at level 1, next start is a new game
        badp = 1; @(negedge clk); badp = 0; @(negedge clk);
        badp = 1; @(negedge clk); badp = 0; @(negedge clk);
        k = news;
        done = 1; fce = 1; @(negedge clk); fce = 0; done = 0; @(negedge clk);
        if (state != `ST_END || !win || hp != 3 || level != 6) begin $display("FAIL level 7 with 2 wrong trains should be CLEAR"); errors = errors + 1; end
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk);
        if (state != `ST_MENU || level != 0) begin $display("FAIL after ALL CLEAR menu should be at level 1 (%0d)", level + 1); errors = errors + 1; end
        // R-37 level 1 shows the rules first: BTND goes back, BTNC starts
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk);
        if (state != `ST_RULES || news != k) begin $display("FAIL R-37 BTNC on level 1 should open RULES (%0d)", state); errors = errors + 1; end
        btn = 5'b00100; @(negedge clk); btn = 0; @(negedge clk);
        if (state != `ST_MENU) begin $display("FAIL R-37 BTND on RULES should go back to MENU"); errors = errors + 1; end
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk);
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk);
        if (state != `ST_PLAY) begin $display("FAIL R-37 BTNC on RULES should start level 1 (%0d)", state); errors = errors + 1; end
        if (news != k + 1 || hp != 3) begin $display("FAIL after ALL CLEAR the next start should be a new game"); errors = errors + 1; end

        // pause -> BTND -> MENU; starting with SW14 still up goes straight to PAUSE
        sp = 1; @(negedge clk); @(negedge clk);
        btn = 5'b00100; @(negedge clk); btn = 0; @(negedge clk);
        if (state != `ST_MENU) begin $display("FAIL BTND in PAUSE should go to MENU (%0d)", state); errors = errors + 1; end
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk);           // level 1: RULES first
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk); @(negedge clk);
        if (state != `ST_PAUSE) begin $display("FAIL start with SW14 up should pause (%0d)", state); errors = errors + 1; end
        sp = 0;

        // R-07 CPU_RESET
        rst = 1; @(negedge clk); rst = 0; @(negedge clk);
        if (state != `ST_MENU || level != 0 || hp != 3) begin $display("FAIL R-07 reset"); errors = errors + 1; end

        if (errors == 0) $display("PASS tb_game_fsm");
        $finish;
    end
endmodule

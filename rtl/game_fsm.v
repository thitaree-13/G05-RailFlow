// ============================================================================
// game_fsm.v  --  game states, level select, game tick, timer, countdown, hearts
// Owner : Thitaree    Task: T-10, T-11, T-12
// Requirements: R-01..R-07, R-09, R-14, R-25, R-28, R-29
// Spec  : RailFlow - Spec: Design ("Game FSM" table and event priority)
//
//   MENU --C (level 1)--> RULES --C--> PLAY   (other levels: MENU --C--> PLAY);  RULES --D--> MENU
//   PLAY --SW14 up--> PAUSE --SW14 down--> COUNTDOWN (3-2-1, real seconds) --> PLAY
//               COUNTDOWN --SW14 up--> PAUSE
//               PLAY --(0 hearts | all done | time 0)--> END: CLEAR --C--> MENU (next level)
//                                                              TRY AGAIN --C--> PLAY (same level)
//                                                              GAME OVER --C--> MENU
//               PAUSE --D--> MENU
// step_ce (the game tick) exists only in PLAY: once per frame, twice with SW15.
// time_left drops every 60 steps, so speeding up also speeds up the clock.
// Hearts carry over between levels; they refill only for a new game
// (after GAME OVER, or CPU_RESET).
// ============================================================================
`include "railflow_pkg.vh"

module game_fsm (
    input  wire         clk,
    input  wire         rst,
    input  wire [4:0]   btn_p,
    input  wire         sw_fast,
    input  wire         sw_pause,    // SW14 level: 1 = pause (R-04)
    input  wire         frame_ce,
    input  wire         vblank2_ce,
    input  wire         crash_p,
    input  wire         arrive_bad_p,// train reached a wrong station
    input  wire         all_done,
    input  wire [7:0]   hdr_time,    // level time limit, seconds
    output wire [2:0]   state,
    output wire [2:0]   level,       // 0..6
    output wire         lvl_load_p,  // pulse: start level
    output wire         step_ce,     // game tick, PLAY only
    output wire [7:0]   time_left,   // seconds
    output wire [1:0]   hearts,      // 0..3
    output wire [1:0]   cd_num,      // countdown digit 3,2,1
    output wire         end_win,     // END: 1 CLEAR
    output wire         end_retry,   // END: 1 TRY AGAIN (time out, lost a heart, replay the level); both 0 = GAME OVER
    output wire         clear_p,     // pulse: level cleared (score bonus)
    output wire         new_game_p,  // pulse: score -> 0
    output wire         restore_p,   // pulse: TRY AGAIN, score back to the level start
    output wire [1:0]   bad_count    // wrong-station trains since the last heart lost to them (R-35)
);
    reg [2:0] st = `ST_MENU;
    reg [2:0] lv = 0;
    reg [7:0] tl = 0;        // time left
    reg [5:0] sub = 0;       // steps inside the current second
    reg [1:0] hp = 3;        // hearts
    reg [1:0] cd = 3;        // countdown digit
    reg [5:0] cd_cnt = 0;    // frames inside the countdown digit
    reg       win = 0;
    reg       retry = 0;
    reg       need_new = 0;  // next start is a new game
    reg       load_r = 0, clear_r = 0, new_r = 0, restore_r = 0;
    reg [1:0] badc = 0;      // wrong-station arrivals, every 3rd costs a heart

    // ---- hearts lost this clock (R-24 crash, R-35 every 3rd wrong station)
    wire       bad_roll = arrive_bad_p && (badc == 2'd2);
    wire [1:0] loss     = {1'b0, crash_p} + {1'b0, bad_roll};
    wire [1:0] hp_ev    = (hp > loss) ? hp - loss : 2'd0;

    wire bc = btn_p[`B_C];
    wire bd = btn_p[`B_D];
    wire bl = btn_p[`B_L];
    wire br = btn_p[`B_R];

    // game tick: only while playing
    wire step = (st == `ST_PLAY) && (frame_ce || (vblank2_ce && sw_fast));

    always @(posedge clk) begin
        load_r    <= 0;
        clear_r   <= 0;
        new_r     <= 0;
        restore_r <= 0;
        if (rst) begin
            st       <= `ST_MENU;
            lv       <= 0;
            tl       <= 0;
            sub      <= 0;
            hp       <= 3;
            cd       <= 3;
            cd_cnt   <= 0;
            win      <= 0;
            retry    <= 0;
            need_new <= 0;
            badc     <= 0;
        end else begin
            case (st)
            `ST_MENU: begin
                if (bl && lv != 0)
                    lv <= lv - 1;
                else if (br && lv != `NUM_LEVELS - 1)
                    lv <= lv + 1;
                else if (bc && lv == 0)
                    st <= `ST_RULES;                   // show the rules before level 1 (R-37)
                else if (bc) begin
                    st     <= `ST_PLAY;
                    load_r <= 1;
                    tl     <= hdr_time;
                    sub    <= 0;
                    badc   <= 0;
                    if (need_new) begin
                        hp       <= 3;
                        new_r    <= 1;
                        need_new <= 0;
                    end
                end
            end
            `ST_PLAY: begin
                // every way to lose costs a heart; GAME OVER only at 0 hearts (R-24, R-25, R-28, R-35)
                // priority: out of hearts > level over (all done) > time out > keep playing
                if (arrive_bad_p) badc <= (badc == 2'd2) ? 2'd0 : badc + 2'd1;
                if (hp_ev == 0) begin
                    hp       <= 0;
                    st       <= `ST_END;
                    win      <= 0;
                    retry    <= 0;
                    need_new <= 1;
                end else if (tl == 0 && !(all_done && step)) begin
                    // time out -> one more heart, TRY AGAIN
                    st <= `ST_END;
                    win <= 0;
                    if (hp_ev == 1) begin
                        hp       <= 0;
                        retry    <= 0;
                        need_new <= 1;
                    end else begin
                        hp        <= hp_ev - 2'd1;
                        retry     <= 1;
                        restore_r <= 1;               // score back to the level start
                    end
                end else if (all_done && step) begin   // checked on a tick: the level is loaded by then
                    hp      <= hp_ev;
                    st      <= `ST_END;
                    win     <= 1;
                    retry   <= 0;
                    clear_r <= 1;
                    if (lv == `NUM_LEVELS - 1) need_new <= 1;   // ALL CLEAR: the run is over
                end else begin
                    hp <= hp_ev;
                    if (sw_pause) begin
                        st <= `ST_PAUSE;
                    end else if (step) begin
                        if (sub == 59) begin
                            sub <= 0;
                            tl  <= tl - 1;
                        end else begin
                            sub <= sub + 1;
                        end
                    end
                end
            end
            `ST_RULES: begin
                if (bc) begin                          // same start as from MENU
                    st     <= `ST_PLAY;
                    load_r <= 1;
                    tl     <= hdr_time;
                    sub    <= 0;
                    badc   <= 0;
                    if (need_new) begin
                        hp       <= 3;
                        new_r    <= 1;
                        need_new <= 0;
                    end
                end else if (bd) begin
                    st <= `ST_MENU;
                end
            end
            `ST_PAUSE: begin
                if (bd) begin
                    st <= `ST_MENU;
                end else if (!sw_pause) begin
                    st     <= `ST_COUNT;
                    cd     <= 3;
                    cd_cnt <= 0;
                end
            end
            `ST_COUNT: begin
                if (sw_pause) begin
                    st <= `ST_PAUSE;                   // switched back up during 3-2-1
                end else if (frame_ce) begin
                    if (cd_cnt == 59) begin
                        cd_cnt <= 0;
                        if (cd == 1) st <= `ST_PLAY;
                        else         cd <= cd - 1;
                    end else begin
                        cd_cnt <= cd_cnt + 1;
                    end
                end
            end
            `ST_END: begin
                if (bc && retry) begin                 // TRY AGAIN: replay the same level straight away
                    st     <= `ST_PLAY;
                    retry  <= 0;
                    load_r <= 1;
                    tl     <= hdr_time;
                    sub    <= 0;
                    badc   <= 0;
                end else if (bc) begin
                    st <= `ST_MENU;
                    if (win && lv != `NUM_LEVELS - 1) lv <= lv + 1;
                    else if (win) lv <= 0;                      // after ALL CLEAR a new run starts at level 1
                end
            end
            default: st <= `ST_MENU;
            endcase
        end
    end

    assign state      = st;
    assign level      = lv;
    assign lvl_load_p = load_r;
    assign step_ce    = step;
    assign time_left  = tl;
    assign hearts     = hp;
    assign cd_num     = cd;
    assign end_win    = win;
    assign end_retry  = retry;
    assign clear_p    = clear_r;
    assign new_game_p = new_r;
    assign restore_p  = restore_r;
    assign bad_count  = badc;

endmodule

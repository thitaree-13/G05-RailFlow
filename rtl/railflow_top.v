// ============================================================================
// railflow_top.v  --  RailFlow top level (T-02)
// Owner : Purapong    Board: Nexys A7-100T    Constraints: constraints/nexys_a7.xdc
// Wires every module together exactly as in the Design Interface table.
// Do not change a port here without changing the spec first.
// ============================================================================
`include "railflow_pkg.vh"

module railflow_top #(
    parameter SIM_FAST = 0        // 1 = tiny screen + short debounce, for whole-game simulation only
) (
    input  wire       CLK100MHZ,
    input  wire       CPU_RESETN,
    input  wire       BTNC, BTNU, BTND, BTNL, BTNR,
    input  wire       SW15,
    input  wire       SW14,
    output wire [3:0] VGA_R, VGA_G, VGA_B,
    output wire       VGA_HS, VGA_VS,
    output wire [7:0] AN,
    output wire       CA, CB, CC, CD, CE, CF, CG,
    output wire       DP
);

    wire clk = CLK100MHZ;

    // ---- internal nets (one per Interface row) ----
    wire         rst;
    wire [4:0]   btn_p;
    wire         sw_fast;
    wire         sw_pause;
    wire         pix_ce;
    wire [9:0]   hcount;
    wire [9:0]   vcount;
    wire         video_on;
    wire         hsync;
    wire         vsync;
    wire         frame_ce;
    wire         vblank2_ce;
    wire [2:0]   state;
    wire [2:0]   level;
    wire         lvl_load_p;
    wire         step_ce;
    wire [7:0]   time_left;
    wire [1:0]   hearts;
    wire [1:0]   cd_num;
    wire         end_win;
    wire         end_retry;
    wire         restore_p;
    wire [1:0]   bad_count;
    wire         clear_p;
    wire         new_game_p;
    wire [26:0]  score;
    wire [26:0]  best;
    wire [31:0]  score_bcd, best_bcd;
    wire         in_end;
    wire [11:0]  ra_tile;
    wire [11:0]  rb_tile;
    wire [16:0]  ctl_item;
    wire [43:0]  ent_info;
    wire [7:0]   hdr_time;
    wire [4:0]   hdr_trains;
    wire [3:0]   hdr_gap;
    wire [2:0]   hdr_n_stn;
    wire [1:0]   hdr_n_ent;
    wire         hdr_gated;
    wire         hdr_express;
    wire [3:0]   hdr_n_ctl;
    wire         spawn_req;
    wire [1:0]   spawn_ent;
    wire [2:0]   spawn_dst;
    wire         spawn_exp;
    wire [4:0]   trains_left;
    wire [13:0]  next_info;
    wire [4:0]   rb_col;
    wire [3:0]   rb_row;
    wire         spawn_ack;
    wire [5:0]   trn_active;
    wire [5:0]   trn_wait;
    wire [5:0]   trn_exp;
    wire [59:0]  trn_x;
    wire [53:0]  trn_y;
    wire [11:0]  trn_dir;
    wire [17:0]  trn_dst;
    wire [5:0]   trn_arrive;
    wire [17:0]  trn_stn;
    wire [3:0]   ctl_idx;
    wire [4:0]   cur_col;
    wire [3:0]   cur_row;
    wire         cur_pt;
    wire [1:0]   cur_live;
    wire [15:0]  point_state;
    wire [3:0]   gate_release_p;
    wire [5:0]   kill_mask;
    wire         crash_p;
    wire         arrive_ok_p;
    wire         arrive_bad_p;
    wire         all_done;
    wire         hud_on;
    wire         hud_dim;
    wire [11:0]  hud_rgb;
    wire [4:0]   ra_col;
    wire [3:0]   ra_row;

    btn_input #(.DEBOUNCE_CYCLES(SIM_FAST ? 4 : 1_000_000)) u_btn_input (
        .clk       (clk),
        .rst_n_raw (CPU_RESETN),
        .btn_raw   ({BTNC, BTNU, BTND, BTNL, BTNR}),
        .sw_raw    (SW15),
        .sw_pause_raw (SW14),
        .rst       (rst),
        .btn_p     (btn_p),
        .sw_fast   (sw_fast),
        .sw_pause  (sw_pause)
    );

    vga_sync #(
        .H_ACTIVE(SIM_FAST ? 8 : 640), .H_FP(SIM_FAST ? 1 : 16), .H_SYNC(SIM_FAST ? 1 : 96), .H_BP(SIM_FAST ? 1 : 48),
        .V_ACTIVE(SIM_FAST ? 4 : 480), .V_FP(SIM_FAST ? 2 : 10), .V_SYNC(SIM_FAST ? 1 : 2),  .V_BP(SIM_FAST ? 20 : 33)
    ) u_vga_sync (
        .clk        (clk),
        .rst        (rst),
        .pix_ce     (pix_ce),
        .hcount     (hcount),
        .vcount     (vcount),
        .video_on   (video_on),
        .hsync      (hsync),
        .vsync      (vsync),
        .frame_ce   (frame_ce),
        .vblank2_ce (vblank2_ce)
    );

    game_fsm u_game_fsm (
        .clk        (clk),
        .rst        (rst),
        .btn_p      (btn_p),
        .sw_fast    (sw_fast),
        .sw_pause   (sw_pause),
        .frame_ce   (frame_ce),
        .vblank2_ce (vblank2_ce),
        .crash_p    (crash_p),
        .arrive_bad_p(arrive_bad_p),
        .all_done   (all_done),
        .hdr_time   (hdr_time),
        .state      (state),
        .level      (level),
        .lvl_load_p (lvl_load_p),
        .step_ce    (step_ce),
        .time_left  (time_left),
        .hearts     (hearts),
        .cd_num     (cd_num),
        .end_win    (end_win),
        .end_retry  (end_retry),
        .clear_p    (clear_p),
        .new_game_p (new_game_p),
        .restore_p  (restore_p),
        .bad_count  (bad_count)
    );

    score_unit u_score_unit (
        .clk          (clk),
        .rst          (rst),
        .new_game_p   (new_game_p),
        .lvl_load_p   (lvl_load_p),
        .restore_p    (restore_p),
        .arrive_ok_p  (arrive_ok_p),
        .arrive_bad_p (arrive_bad_p),
        .clear_p      (clear_p),
        .time_left    (time_left),
        .hearts       (hearts),
        .in_end       (in_end),
        .score        (score),
        .best         (best)
    );

    assign in_end = (state == `ST_END);

    // score and best score as digits for the screen (END pop-up, MENU)
    bin2bcd u_bcd_score (.clk(clk), .rst(rst), .bin_in(score), .bcd(score_bcd));
    bin2bcd u_bcd_best  (.clk(clk), .rst(rst), .bin_in(best),  .bcd(best_bcd));

    sevenseg #(.SCAN_BIT(SIM_FAST ? 2 : 16)) u_sevenseg (
        .clk   (clk),
        .rst   (rst),
        .score (score),
        .an    (AN),
        .seg   ({CG, CF, CE, CD, CC, CB, CA}),
        .dp    (DP)
    );

    level_rom u_level_rom (
        .clk         (clk),
        .level       (level),
        .ra_col      (ra_col),
        .ra_row      (ra_row),
        .ra_tile     (ra_tile),
        .rb_col      (rb_col),
        .rb_row      (rb_row),
        .rb_tile     (rb_tile),
        .ctl_idx     (ctl_idx),
        .ctl_item    (ctl_item),
        .ent_info    (ent_info),
        .hdr_time    (hdr_time),
        .hdr_trains  (hdr_trains),
        .hdr_gap     (hdr_gap),
        .hdr_n_stn   (hdr_n_stn),
        .hdr_n_ent   (hdr_n_ent),
        .hdr_gated   (hdr_gated),
        .hdr_express (hdr_express),
        .hdr_n_ctl   (hdr_n_ctl)
    );

    spawner u_spawner (
        .clk         (clk),
        .rst         (rst),
        .step_ce     (step_ce),
        .lvl_load_p  (lvl_load_p),
        .hdr_trains  (hdr_trains),
        .hdr_gap     (hdr_gap),
        .hdr_n_stn   (hdr_n_stn),
        .hdr_n_ent   (hdr_n_ent),
        .hdr_express (hdr_express),
        .ent_info    (ent_info),
        .spawn_ack   (spawn_ack),
        .spawn_req   (spawn_req),
        .spawn_ent   (spawn_ent),
        .spawn_dst   (spawn_dst),
        .spawn_exp   (spawn_exp),
        .trains_left (trains_left),
        .next_info   (next_info)
    );

    train_ctrl u_train_ctrl (
        .clk            (clk),
        .rst            (rst),
        .step_ce        (step_ce),
        .lvl_load_p     (lvl_load_p),
        .spawn_req      (spawn_req),
        .spawn_ent      (spawn_ent),
        .spawn_dst      (spawn_dst),
        .spawn_exp      (spawn_exp),
        .ent_info       (ent_info),
        .rb_tile        (rb_tile),
        .point_state    (point_state),
        .gate_release_p (gate_release_p),
        .hdr_gated      (hdr_gated),
        .kill_mask      (kill_mask),
        .rb_col         (rb_col),
        .rb_row         (rb_row),
        .spawn_ack      (spawn_ack),
        .trn_active     (trn_active),
        .trn_wait       (trn_wait),
        .trn_exp        (trn_exp),
        .trn_x          (trn_x),
        .trn_y          (trn_y),
        .trn_dir        (trn_dir),
        .trn_dst        (trn_dst),
        .trn_arrive     (trn_arrive),
        .trn_stn        (trn_stn)
    );

    control_unit u_control_unit (
        .clk            (clk),
        .rst            (rst),
        .state          (state),
        .btn_p          (btn_p),
        .lvl_load_p     (lvl_load_p),
        .hdr_n_ctl      (hdr_n_ctl),
        .ctl_item       (ctl_item),
        .trn_active     (trn_active),
        .trn_x          (trn_x),
        .trn_y          (trn_y),
        .trn_wait       (trn_wait),
        .ctl_idx        (ctl_idx),
        .cur_col        (cur_col),
        .cur_row        (cur_row),
        .cur_pt         (cur_pt),
        .cur_live       (cur_live),
        .point_state    (point_state),
        .gate_release_p (gate_release_p)
    );

    event_detect u_event_detect (
        .clk          (clk),
        .rst          (rst),
        .step_ce      (step_ce),
        .lvl_load_p   (lvl_load_p),
        .trn_active   (trn_active),
        .trn_x        (trn_x),
        .trn_y        (trn_y),
        .trn_dst      (trn_dst),
        .trn_arrive   (trn_arrive),
        .trn_stn      (trn_stn),
        .trains_left  (trains_left),
        .kill_mask    (kill_mask),
        .crash_p      (crash_p),
        .arrive_ok_p  (arrive_ok_p),
        .arrive_bad_p (arrive_bad_p),
        .all_done     (all_done)
    );

    hud_draw u_hud_draw (
        .clk         (clk),
        .rst         (rst),
        .pix_ce      (pix_ce),
        .hcount      (hcount),
        .vcount      (vcount),
        .state       (state),
        .level       (level),
        .time_left   (time_left),
        .hearts      (hearts),
        .cd_num      (cd_num),
        .end_win     (end_win),
        .trains_left (trains_left),
        .next_info   (next_info),
        .score_bcd   (score_bcd),
        .best_bcd    (best_bcd),
        .end_retry   (end_retry),
        .bad_count   (bad_count),
        .sw_fast     (sw_fast),
        .hud_on      (hud_on),
        .hud_dim     (hud_dim),
        .hud_rgb     (hud_rgb)
    );

    renderer u_renderer (
        .clk         (clk),
        .rst         (rst),
        .pix_ce      (pix_ce),
        .hcount      (hcount),
        .vcount      (vcount),
        .video_on    (video_on),
        .hsync       (hsync),
        .vsync       (vsync),
        .state       (state),
        .ra_tile     (ra_tile),
        .ra_col      (ra_col),
        .ra_row      (ra_row),
        .trn_active  (trn_active),
        .trn_wait    (trn_wait),
        .trn_exp     (trn_exp),
        .trn_x       (trn_x),
        .trn_y       (trn_y),
        .trn_dir     (trn_dir),
        .trn_dst     (trn_dst),
        .cur_col     (cur_col),
        .cur_row     (cur_row),
        .cur_pt      (cur_pt),
        .cur_live    (cur_live),
        .point_state (point_state),
        .hud_on      (hud_on),
        .hud_dim     (hud_dim),
        .hud_rgb     (hud_rgb),
        .vga_r       (VGA_R),
        .vga_g       (VGA_G),
        .vga_b       (VGA_B),
        .vga_hs      (VGA_HS),
        .vga_vs      (VGA_VS)
    );

endmodule

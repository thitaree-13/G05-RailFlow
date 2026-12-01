// ============================================================================
// hud_draw.v  --  HUD bar, pop-ups and the MENU screen (V1 Pixel look)
// Owner : Napassanan    Task: T-33
// Requirements: R-12, R-13, R-15, R-16, R-18, R-19
//
// Works on the pixel (hcount, vcount), which stays still for 4 clocks:
//   clock 1  which text box is hit -> string ROM address
//   clock 2  character code -> font ROM address
//   clock 3  font row ready -> hud_on / hud_rgb valid (renderer samples them
//            at the next pix_ce together with its own colour)
// Text boxes are listed once with the TXT macro: position, scale (1 << SH),
// string from str.mem (tools/make_sprites.py), colour, and when to show it.
// Codes 48..56 in a string are live values (level, time, trains left, ...).
// ============================================================================
`include "railflow_pkg.vh"
`include "hud_strings.vh"

module hud_draw (
    input  wire         clk,
    input  wire         rst,
    input  wire         pix_ce,
    input  wire [9:0]   hcount,
    input  wire [9:0]   vcount,
    input  wire [2:0]   state,
    input  wire [2:0]   level,
    input  wire [7:0]   time_left,
    input  wire [1:0]   hearts,
    input  wire [1:0]   cd_num,
    input  wire         end_win,
    input  wire [4:0]   trains_left,
    input  wire [13:0]  next_info,   // 2 x {valid, ent[1:0], dst[2:0], exp}
    input  wire [31:0]  score_bcd,   // 8 BCD digits of the score (END pop-up)
    input  wire [31:0]  best_bcd,    // 8 BCD digits of the best score (MENU)
    input  wire         end_retry,   // END is TRY AGAIN
    input  wire [1:0]   bad_count,   // wrong-station marks (0..2)
    input  wire         sw_fast,     // SW15 up: show X2 in the HUD bar
    output wire         hud_on,      // this pixel belongs to HUD / pop-up / MENU
    output wire         hud_dim,     // darken the field under a pop-up
    output wire [11:0]  hud_rgb
);
    wire [9:0] hx = hcount;
    wire [9:0] vy = vcount;

    wire s_menu  = (state == `ST_MENU);
    wire s_pause = (state == `ST_PAUSE);
    wire s_count = (state == `ST_COUNT);
    wire s_end   = (state == `ST_END);
    wire s_rules = (state == `ST_RULES);
    wire s_full  = s_menu || s_rules;       // full-screen pages: no HUD bar, no field
    wire popup   = s_pause || s_count || s_end;
    wire all_clr = s_end && end_win && (level == 3'd6);   // last level cleared: the run is complete

    wire [6:0] nx0 = next_info[6:0];
    wire [6:0] nx1 = next_info[13:7];

    // ------------------------------------------------------------ text boxes
    reg        t_hit;
    reg  [8:0] t_addr;
    reg  [2:0] t_gx, t_gy;
    reg [11:0] t_col;

`define TXT(X0, Y0, SH, OFF, LEN, COL, EN) \
    if (!t_hit && (EN) && hx >= (X0) && hx < (X0) + ((LEN) << (3 + (SH))) && vy >= (Y0) && vy < (Y0) + (8 << (SH))) begin \
        t_hit = 1; t_addr = (OFF) + ((hx - (X0)) >> (3 + (SH))); \
        t_gx = (hx - (X0)) >> (SH); t_gy = (vy - (Y0)) >> (SH); t_col = COL; end

    always @* begin
        t_hit = 0; t_addr = 0; t_gx = 0; t_gy = 0; t_col = `C_WHITE;
        // HUD bar (not on MENU / RULES)
        `TXT( 66, 16, 0, `STR_LEVEL,   `LEN_LEVEL,   `C_LABEL,  !s_full)
        `TXT(130, 16, 0, `STR_TIME,    `LEN_TIME,    `C_LABEL,  !s_full)
        `TXT(194, 16, 0, `STR_LEFT,    `LEN_LEFT,    `C_LABEL,  !s_full)
        `TXT( 66, 30, 1, `STR_V_LEVEL, `LEN_V_LEVEL, `C_YELLOW, !s_full)
        `TXT(130, 30, 1, `STR_V_TIME,  `LEN_V_TIME,  (time_left <= 10) ? `C_STN0 : `C_YELLOW, !s_full)
        `TXT(194, 30, 1, `STR_V_LEFT,  `LEN_V_LEFT,  `C_YELLOW, !s_full)
        `TXT(358, 25, 1, `STR_HELP3 + 11, 2,         `C_YELLOW, !s_full && sw_fast)   // "X2" = last 2 chars of "SW15 SPEED X2"
        `TXT(420, 27, 0, `STR_NEXT,    `LEN_NEXT,    `C_LABEL,  !s_full)
        `TXT(474, 27, 0, `STR_N0,      `LEN_N0,      `C_WHITE,  !s_full && nx0[6])
        `TXT(546, 27, 0, `STR_N1,      `LEN_N1,      `C_WHITE,  !s_full && nx1[6])
        // pop-ups
        `TXT(224, 196, 2, `STR_PAUSED, `LEN_PAUSED, `C_YELLOW, s_pause)
        `TXT(244, 256, 0, `STR_RESUME, `LEN_RESUME, `C_WHITE,  s_pause)
        `TXT(284, 272, 0, `STR_QUIT,   `LEN_QUIT,   `C_LABEL,  s_pause)
        `TXT(288, 208, 3, `STR_CD,     `LEN_CD,     `C_YELLOW, s_count)
        `TXT(224, 192, 2, `STR_CLEAR,  `LEN_CLEAR,  `C_YELLOW, s_end && end_win && !all_clr)
        `TXT(176, 192, 2, `STR_ALLCLR, `LEN_ALLCLR, `C_YELLOW, all_clr)
        `TXT(176, 192, 2, `STR_OVER,   `LEN_OVER,   `C_STN0,   s_end && !end_win && !end_retry)
        `TXT(176, 192, 2, `STR_RETRY,  `LEN_RETRY,  `C_RED_BTN,s_end && end_retry)
        `TXT(208, 236, 1, `STR_SCORE,  `LEN_SCORE,  `C_WHITE,  s_end)
        `TXT(280, 264, 0, `STR_PRESS,  `LEN_PRESS,  `C_WHITE,  s_end)
        // MENU screen
        `TXT( 64,  96, 3, `STR_TITLE,  `LEN_TITLE,  `C_YELLOW, s_menu)
        `TXT(232, 220, 1, `STR_MENU_LV,`LEN_MENU_LV,`C_WHITE,  s_menu)
        `TXT(268, 260, 0, `STR_BEST,   `LEN_BEST,   `C_YELLOW, s_menu)
        `TXT(256, 300, 0, `STR_HELP1,  `LEN_HELP1,  `C_LABEL,  s_menu)
        `TXT(280, 316, 0, `STR_HELP2,  `LEN_HELP2,  `C_LABEL,  s_menu)
        `TXT(268, 332, 0, `STR_HELP3,  `LEN_HELP3,  `C_LABEL,  s_menu)
        `TXT(280, 348, 0, `STR_HELP4,  `LEN_HELP4,  `C_LABEL,  s_menu)
        // RULES screen (before level 1), lines centred: x0 = 320 - len * 8 at scale x2
        `TXT(144,  48, 2, `STR_R_TITLE,`LEN_R_TITLE,`C_YELLOW, s_rules)
        `TXT(144, 112, 1, `STR_R1,     `LEN_R1,     `C_WHITE,  s_rules)
        `TXT(120, 132, 1, `STR_R2,     `LEN_R2,     `C_WHITE,  s_rules)
        `TXT(136, 168, 1, `STR_R3,     `LEN_R3,     `C_WHITE,  s_rules)
        `TXT(144, 188, 1, `STR_R4,     `LEN_R4,     `C_WHITE,  s_rules)
        `TXT(144, 224, 1, `STR_R5,     `LEN_R5,     `C_WHITE,  s_rules)
        `TXT(216, 260, 1, `STR_R6,     `LEN_R6,     12'hF46,   s_rules)
        `TXT( 56, 280, 1, `STR_R7,     `LEN_R7,     12'hF46,   s_rules)
        `TXT(120, 316, 1, `STR_R8,     `LEN_R8,     `C_WHITE,  s_rules)
        `TXT(168, 400, 1, `STR_R9,     `LEN_R9,     `C_YELLOW, s_rules)
    end

    // ------------------------------------------------------------ ROMs
    reg [7:0] str_rom  [0:511];   // 512 x 8: strings (rules screen included)
    reg [7:0] font_rom [0:511];
    initial begin
        $readmemh("str.mem", str_rom);
        $readmemh("font.mem", font_rom);
    end

    reg [7:0] str_q = 0;
    reg [7:0] font_q = 0;

    // live values
    wire [3:0] t_hund = time_left / 100;
    wire [3:0] t_tens = (time_left / 10) % 10;
    wire [3:0] t_ones = time_left % 10;
    wire [3:0] l_tens = trains_left / 10;
    wire [3:0] l_ones = trains_left % 10;
    // score / best digit codes (0x80 | sel << 3 | pos): leading zeros print as a space
    wire [31:0] dsel   = str_q[3] ? best_bcd : score_bcd;
    wire [2:0]  dpos   = str_q[2:0];
    wire [3:0]  dval   = dsel[dpos*4 +: 4];
    wire [31:0] dabove = dsel >> (dpos * 4);              // this digit and all higher ones
    wire        dshow  = (dpos == 0) || (dabove != 0);
    reg  [5:0] ch;
    always @* begin
        if (str_q[7]) ch = dshow ? {2'd0, dval} : 6'd36;
        else
        case (str_q)
        8'd48: ch = {3'd0, level} + 6'd1;
        8'd49: ch = {2'd0, t_hund};
        8'd50: ch = {2'd0, t_tens};
        8'd51: ch = {2'd0, t_ones};
        8'd52: ch = {2'd0, l_tens};
        8'd53: ch = {2'd0, l_ones};
        8'd54: ch = {4'd0, cd_num};
        8'd55: ch = 6'd10 + {4'd0, nx0[5:4]};   // entry letter A..D
        8'd56: ch = 6'd10 + {4'd0, nx1[5:4]};
        default: ch = str_q[5:0];
        endcase
    end

    always @(posedge clk) begin
        str_q  <= str_rom[t_addr];
        font_q <= font_rom[{ch, t_gy}];
    end
    wire t_px = t_hit && font_q[3'd7 - t_gx];

    // ------------------------------------------------------------ graphics
    // station colours (also used for the NEXT boxes)
    reg [11:0] c0, c1;
    always @* begin
        case (nx0[3:1])
        3'd0: c0 = `C_STN0;  3'd1: c0 = `C_STN1;  3'd2: c0 = `C_STN2;
        3'd3: c0 = `C_STN3;  3'd4: c0 = `C_STN4;  default: c0 = `C_STN5;
        endcase
        case (nx1[3:1])
        3'd0: c1 = `C_STN0;  3'd1: c1 = `C_STN1;  3'd2: c1 = `C_STN2;
        3'd3: c1 = `C_STN3;  3'd4: c1 = `C_STN4;  default: c1 = `C_STN5;
        endcase
    end

    // heart 7 x 6 drawn x3 at x 260 / 286 / 312, y 24
    reg [6:0] heart_row;
    wire [9:0] hy_rel = vy - 10'd24;
    always @* begin
        case (hy_rel[9:0] / 3)
        10'd0: heart_row = 7'b0110110;
        10'd1: heart_row = 7'b1111111;
        10'd2: heart_row = 7'b1111111;
        10'd3: heart_row = 7'b0111110;
        10'd4: heart_row = 7'b0011100;
        10'd5: heart_row = 7'b0001000;
        default: heart_row = 7'b0000000;
        endcase
    end
    wire in_heart_y = (vy >= 24) && (vy < 42);
    wire [9:0] hk0 = hx - 10'd260;
    wire [9:0] hk1 = hx - 10'd286;
    wire [9:0] hk2 = hx - 10'd312;
    wire on_h0 = in_heart_y && hk0 < 21 && heart_row[6 - hk0 / 3];
    wire on_h1 = in_heart_y && hk1 < 21 && heart_row[6 - hk1 / 3];
    wire on_h2 = in_heart_y && hk2 < 21 && heart_row[6 - hk2 / 3];
    wire h_full = (on_h0 && hearts >= 1) || (on_h1 && hearts >= 2) || (on_h2 && hearts >= 3);
    wire h_any  = on_h0 || on_h1 || on_h2;

    // wrong-station marks: an X 7 x 7 under each heart (x 267 / 293 / 319, y 46), lit for each wrong train (R-35)
    wire [9:0] xm_dy = vy - 10'd46;
    wire [9:0] xm0 = hx - 10'd267;
    wire [9:0] xm1 = hx - 10'd293;
    wire [9:0] xm2 = hx - 10'd319;
    wire xm_y  = (vy >= 46) && (vy < 53);
    wire on_x0 = xm_y && xm0 < 7 && (xm0 == xm_dy || xm0 + xm_dy == 6);
    wire on_x1 = xm_y && xm1 < 7 && (xm1 == xm_dy || xm1 + xm_dy == 6);
    wire on_x2 = xm_y && xm2 < 7 && (xm2 == xm_dy || xm2 + xm_dy == 6);
    wire x_any = on_x0 || on_x1 || on_x2;
    wire x_lit = (on_x0 && bad_count >= 1) || (on_x1 && bad_count >= 2) || (on_x2 && bad_count >= 3);

    // pause button 40 x 40 at (12, 10)
    wire pb_in     = hx >= 12 && hx < 52 && vy >= 10 && vy < 50;
    wire pb_border = pb_in && (hx < 15 || hx >= 49 || vy < 13 || vy >= 47);
    wire pb_bar    = vy >= 22 && vy < 38 && ((hx >= 23 && hx < 29) || (hx >= 35 && hx < 41));

    // NEXT boxes: k = 0 at x 468, k = 1 at x 540, 62 x 34 at y 14
    wire [9:0] nb0 = hx - 10'd468;
    wire [9:0] nb1 = hx - 10'd540;
    wire nb_y   = vy >= 14 && vy < 48;
    wire in_nb0 = nb_y && nb0 < 62 && nx0[6];
    wire in_nb1 = nb_y && nb1 < 62 && nx1[6];
    wire [9:0] nbx = in_nb0 ? nb0 : nb1;                 // x inside the box
    wire nb_edge = (nbx < 2 || nbx >= 60 || vy < 16 || vy >= 46);
    // mini locomotive inside the box: cab x 20..29, body x 28..55, y 22..39
    wire mt_cab  = nbx >= 20 && nbx < 30 && vy >= 22 && vy < 38;
    wire mt_win  = nbx >= 22 && nbx < 28 && vy >= 24 && vy < 29;
    wire mt_body = nbx >= 30 && nbx < 55 && vy >= 26 && vy < 38;
    wire mt_chim = nbx >= 47 && nbx < 51 && vy >= 20 && vy < 26;
    wire mt_whl  = vy >= 38 && vy < 42 && ((nbx >= 24 && nbx < 28) || (nbx >= 34 && nbx < 38) || (nbx >= 44 && nbx < 48));
    wire mt_exp  = (in_nb0 ? nx0[0] : nx1[0]) && vy >= 31 && vy < 33 && nbx >= 30 && nbx < 55;

    // pop-up box 320 x 128 at (160, 176)
    wire pu_in     = hx >= 160 && hx < 480 && vy >= 176 && vy < 304;
    wire pu_border = pu_in && (hx < 164 || hx >= 476 || vy < 180 || vy >= 300);

    // ------------------------------------------------------------ mux
    reg        on;
    reg [11:0] rgb;
    always @* begin
        on  = 0;
        rgb = `C_HUD_BG;
        if (s_menu || s_rules) begin
            on = 1;
            if (t_px)                                   rgb = t_col;
            else if (s_menu  && vy >= 176 && vy < 180 && hx >= 64 && hx < 576) rgb = `C_YELLOW;
            else if (s_rules && vy >= 92  && vy < 96  && hx >= 64 && hx < 576) rgb = `C_YELLOW;
            else                                        rgb = `C_HUD_BG;
        end else if (vy < 64) begin
            on = 1;
            if (t_px)                         rgb = t_col;
            else if (vy >= 60)                rgb = `C_OUTLINE;
            else if (pb_border)               rgb = `C_WHITE;
            else if (pb_in && pb_bar)         rgb = `C_WHITE;
            else if (pb_in)                   rgb = `C_RED_BTN;
            else if (h_any)                   rgb = h_full ? 12'hF46 : 12'h335;
            else if (x_any)                   rgb = x_lit ? 12'hF46 : 12'h335;
            else if (in_nb0 || in_nb1) begin
                if (nb_edge)                  rgb = `C_OUTLINE;
                else if (mt_win)              rgb = 12'hBEF;
                else if (mt_cab || mt_chim || mt_whl) rgb = (mt_whl ? 12'h111 : 12'h124);
                else if (mt_exp)              rgb = `C_WHITE;
                else if (mt_body)             rgb = in_nb0 ? c0 : c1;
                else                          rgb = `C_NEXT_BOX;
            end
            else                              rgb = `C_HUD_BG;
        end else if (popup && pu_in) begin
            on = 1;
            if (pu_border)                    rgb = `C_WHITE;
            else if (t_px)                    rgb = t_col;
            else                              rgb = `C_HUD_BG;
        end
    end

    assign hud_on  = on;
    assign hud_dim = popup && !on;
    assign hud_rgb = rgb;

endmodule

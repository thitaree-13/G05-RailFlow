// ============================================================================
// renderer.v  --  draws the field (V1 Pixel look) and merges the HUD
// Owner : Purapong    Task: T-42, T-43    Requirements: R-10, R-11
//
// The pixel (hcount, vcount) stays still for 4 clocks after each pix_ce:
//   clock 1  tile address = pixel's tile; train hit test (6 slots, first wins)
//            -> train sprite ROM address (port A)
//   clock 2  tile word ready -> decor / station shape sprite address (port B)
//   clock 3  both sprite pixels ready -> colour (comb)
//   pix_ce   colour, hsync, vsync are registered -> output is 1 pixel late,
//            and hsync/vsync are delayed by the same register
// Layers, top first: HUD > cursor > trains > station / tunnel / decor >
//                    point lamp > rails (set branch bright) > river / grass
// Train sprites face right in the ROM; the other 3 directions come from
// mirroring x or swapping x/y while reading.
// ============================================================================
`include "railflow_pkg.vh"

module renderer (
    input  wire         clk,
    input  wire         rst,
    input  wire         pix_ce,
    input  wire [9:0]   hcount,
    input  wire [9:0]   vcount,
    input  wire         video_on,
    input  wire         hsync,
    input  wire         vsync,
    input  wire [2:0]   state,
    input  wire [11:0]  ra_tile,
    output wire [4:0]   ra_col,
    output wire [3:0]   ra_row,
    input  wire [5:0]   trn_active,
    input  wire [5:0]   trn_wait,
    input  wire [5:0]   trn_exp,
    input  wire [59:0]  trn_x,
    input  wire [53:0]  trn_y,
    input  wire [11:0]  trn_dir,
    input  wire [17:0]  trn_dst,
    input  wire [4:0]   cur_col,
    input  wire [3:0]   cur_row,
    input  wire         cur_pt,      // cursor is on a point
    input  wire [1:0]   cur_live,    // side that point is set to
    input  wire [15:0]  point_state,
    input  wire         hud_on,
    input  wire         hud_dim,
    input  wire [11:0]  hud_rgb,
    output wire [3:0]   vga_r,
    output wire [3:0]   vga_g,
    output wire [3:0]   vga_b,
    output wire         vga_hs,
    output wire         vga_vs
);
    wire [9:0] x  = hcount;
    wire [9:0] y  = vcount;
    wire [9:0] fy = y - 10'd64;            // y inside the field
    wire [4:0] lx = x[4:0];
    wire [4:0] ly = y[4:0];                // 64 is a multiple of 32
    wire       field = (y >= 64);

    assign ra_col = x[9:5];
    assign ra_row = fy[8:5];

    // frame counter for blinking and waves
    reg [7:0] frame = 0;
    always @(posedge clk)
        if (pix_ce && hcount == 0 && vcount == 0) frame <= frame + 1;

    // ---------------------------------------------------------------- sprite ROM
    reg [3:0] spr [0:8191];
    initial $readmemh("sprite.mem", spr);
    reg [12:0] sa_addr, sb_addr;
    reg [3:0]  sa_q = 0, sb_q = 0;
    always @(posedge clk) begin
        sa_q <= spr[sa_addr];
        sb_q <= spr[sb_addr];
    end

    // ---------------------------------------------------------------- trains
    reg        tr_hit;
    reg [2:0]  tr_dst;
    reg        tr_blink;
    integer i;
    reg [9:0]  tx;
    reg [8:0]  ty;
    reg [1:0]  td;
    reg [10:0] dxh, dyh, dxv, dyv;
    reg [4:0]  sx;
    reg [3:0]  sy;
    always @* begin
        tr_hit = 0; tr_dst = 0; tr_blink = 0; sa_addr = 0;
        sx = 0; sy = 0;
        for (i = 0; i < 6; i = i + 1) begin
            tx  = trn_x[i*10 +: 10];
            ty  = trn_y[i*9 +: 9];
            td  = trn_dir[i*2 +: 2];
            dxh = {1'b0, x} + 11'd20 - {1'b0, tx};
            dyh = {1'b0, y} + 11'd10 - {2'b0, ty};
            dxv = {1'b0, x} + 11'd10 - {1'b0, tx};
            dyv = {1'b0, y} + 11'd20 - {2'b0, ty};
            if (!tr_hit && trn_active[i]) begin
                if ((td == `D_E || td == `D_W) && dxh < 40 && dyh < 20) begin
                    tr_hit = 1;
                    sx = (td == `D_E) ? dxh[5:1] : 5'd19 - dxh[5:1];
                    sy = dyh[4:1];
                end else if ((td == `D_N || td == `D_S) && dxv < 20 && dyv < 40) begin
                    tr_hit = 1;
                    sx = (td == `D_N) ? 5'd19 - dyv[5:1] : dyv[5:1];
                    sy = dxv[4:1];
                end
                if (tr_hit) begin
                    tr_dst   = trn_dst[i*3 +: 3];
                    tr_blink = trn_wait[i] && frame[4];
                    sa_addr  = {3'd0, trn_exp[i], sy, sx};
                end
            end
        end
    end

    // ---------------------------------------------------------------- tile
    wire [3:0] t_type = ra_tile[11:8];
    wire [1:0] t_dir  = ra_tile[7:6];
    wire       t_turn = ra_tile[5];
    wire [3:0] t_id   = ra_tile[3:0];
    wire       is_pt  = (t_type == `T_POINT);
    wire       real_pt = is_pt && (t_id != 4'd15);           // id 15 = merge
    wire [1:0] p_str  = t_dir ^ 2'd2;                        // straight side
    wire [1:0] p_div  = (t_dir ^ 2'd2) + (t_turn ? 2'd1 : 2'd3);
    wire       p_set  = point_state[t_id];
    wire [1:0] set_side = p_set ? p_div : p_str;

    // arms: bit 0 N, 1 E, 2 S, 3 W
    reg [3:0] arms;
    always @* begin
        case (t_type)
        `T_H:       arms = 4'b1010;
        `T_V:       arms = 4'b0101;
        `T_NE:      arms = 4'b0011;
        `T_NW:      arms = 4'b1001;
        `T_SE:      arms = 4'b0110;
        `T_SW:      arms = 4'b1100;
        `T_CROSS:   arms = 4'b1111;
        `T_POINT:   arms = (4'b0001 << t_dir) | (4'b0001 << p_str) | (4'b0001 << p_div);
        `T_ENTRY:   arms = 4'b0001 << t_dir;
        `T_STATION: arms = 4'b0001 << t_dir;
        default:    arms = 4'b0000;
        endcase
    end

    // which arm bands is this pixel in
    wire vband = (lx >= 8) && (lx < 24);
    wire hband = (ly >= 8) && (ly < 24);
    wire in_n  = arms[0] && vband && (ly < 24);
    wire in_s  = arms[2] && vband && (ly >= 8);
    wire in_e  = arms[1] && hband && (lx >= 8);
    wire in_w  = arms[3] && hband && (lx < 24);
    wire in_v  = in_n || in_s;
    wire in_h  = in_e || in_w;
    wire [4:0] perp_v = lx, perp_h = ly;
    wire rail_v = in_v && (perp_v < 11 || perp_v >= 21);
    wire rail_h = in_h && (perp_h < 11 || perp_h >= 21);
    wire slp_v  = in_v && (ly % 10) < 4;
    wire slp_h  = in_h && (lx % 10) < 4;
    wire rail_px = rail_v || rail_h;
    wire slp_px  = slp_v || slp_h;
    // point display (A + C):
    //   the branch the point is set to glows on its outer 12 px; the other branch loses its steel
    //   rails there (dim sleepers only), so the tile reads as track going the live way.
    //   With the cursor on this point in PLAY, only the other branch blinks bright (frame[4]):
    //   it shows the way BTNU would switch to. The live branch stays as it is.
    wire cur_here = (state == `ST_PLAY) && (x[9:5] == cur_col) && (fy[8:5] == cur_row);
    wire [1:0] e_live = p_set ? p_div : p_str;
    wire [1:0] e_off  = p_set ? p_str : p_div;
    wire live_out = (e_live == `D_N) ? (in_n && ly < 12) : (e_live == `D_E) ? (in_e && lx >= 20) :
                    (e_live == `D_S) ? (in_s && ly >= 20) : (in_w && lx < 12);
    wire off_out  = (e_off  == `D_N) ? (in_n && ly < 12) : (e_off  == `D_E) ? (in_e && lx >= 20) :
                    (e_off  == `D_S) ? (in_s && ly >= 20) : (in_w && lx < 12);
    wire in_live  = (e_live == `D_N) ? in_n : (e_live == `D_E) ? in_e : (e_live == `D_S) ? in_s : in_w;
    wire pt_cut   = real_pt && off_out && !in_live;              // never cut the live band
    // selected point: the glow runs on 12 px into the next tile along the live route (blinks with it)
    wire [4:0] tcol = x[9:5];
    wire [3:0] trow = fy[8:5];
    wire nb_e = (cur_live == `D_E) && tcol == cur_col + 5'd1 && trow == cur_row && in_w && lx < 12;
    wire nb_w = (cur_live == `D_W) && tcol == cur_col - 5'd1 && trow == cur_row && in_e && lx >= 20;
    wire nb_s = (cur_live == `D_S) && trow == cur_row + 4'd1 && tcol == cur_col && in_n && ly < 12;
    wire nb_n = (cur_live == `D_N) && trow == cur_row - 4'd1 && tcol == cur_col && in_s && ly >= 20;
    wire ext_glow = (state == `ST_PLAY) && cur_pt && !frame[4] && field &&
                    (nb_e || nb_w || nb_s || nb_n) && (rail_px || slp_px);
    wire pt_prev  = pt_cut && cur_here && frame[4] && (rail_px || slp_px);
    wire pt_glow  = (real_pt && live_out && (rail_px || slp_px)) || pt_prev;

    // point lamp, 8 x 8 in the tile corner
    wire lamp_in   = real_pt && lx >= 1 && lx < 9 && ly >= 1 && ly < 9;
    wire lamp_edge = lx == 1 || lx == 8 || ly == 1 || ly == 8;

    // station building, tunnel, decor
    wire stn_in   = (t_type == `T_STATION) && lx >= 2 && lx < 30 && ly >= 2 && ly < 30;
    wire stn_edge = lx == 2 || lx == 29 || ly == 2 || ly == 29 || ly == 12;
    wire stn_roof = ly < 12;
    wire shp_in   = stn_in && lx >= 10 && lx < 22 && ly >= 15 && ly < 27;
    wire tun_in   = (t_type == `T_ENTRY) && lx < 20 && ly >= 2 && ly < 30;
    wire tun_edge = lx >= 17 || ly < 4 || ly >= 28;
    wire tree_in  = (t_type == `T_EMPTY) && (t_id == 4'd1) && lx >= 4 && lx < 28 && ly >= 2 && ly < 30;
    wire house_in = (t_type == `T_EMPTY) && (t_id == 4'd2) && lx >= 2 && lx < 30 && ly >= 2 && ly < 30;
    wire [4:0] lx4 = lx - 5'd4;
    wire [4:0] lx2 = lx - 5'd2;
    wire [4:0] ly2 = ly - 5'd2;
    wire [4:0] lxs = lx - 5'd10;
    wire [4:0] lys = ly - 5'd15;
    always @* begin
        if (shp_in)        sb_addr = {4'd6 + t_id, lys[4:1], 1'b0, lxs[4:1]};
        else if (tree_in)  sb_addr = {4'd2, 1'b0, ly2[4:2], 2'd0, lx4[4:2]};
        else if (house_in) sb_addr = {4'd3, 1'b0, ly2[4:2], 2'd0, lx2[4:2]};
        else               sb_addr = 0;
    end

    // ---------------------------------------------------------------- colours
    reg [11:0] stn_c, dst_c;
    always @* begin
        case (t_id[2:0])
        3'd0: stn_c = `C_STN0;  3'd1: stn_c = `C_STN1;  3'd2: stn_c = `C_STN2;
        3'd3: stn_c = `C_STN3;  3'd4: stn_c = `C_STN4;  default: stn_c = `C_STN5;
        endcase
        case (tr_dst)
        3'd0: dst_c = `C_STN0;  3'd1: dst_c = `C_STN1;  3'd2: dst_c = `C_STN2;
        3'd3: dst_c = `C_STN3;  3'd4: dst_c = `C_STN4;  default: dst_c = `C_STN5;
        endcase
    end

    // palette index -> colour; index 4/5 = body colour (given) / darker body
    reg [11:0] pa_c, pb_c;
    wire [11:0] dst_dk = (dst_c >> 1) & 12'h777;
    always @* begin
        case (sa_q)
        4'd1:  pa_c = `C_OUTLINE;
        4'd2:  pa_c = 12'h124;
        4'd3:  pa_c = 12'hBEF;
        4'd4:  pa_c = dst_c;
        4'd5:  pa_c = dst_dk;
        4'd6:  pa_c = `C_WHITE;
        default: pa_c = 12'h111;
        endcase
        case (sb_q)
        4'd4:  pb_c = stn_c;
        4'd9:  pb_c = 12'h272;
        4'd10: pb_c = `C_GRASS_A;
        4'd11: pb_c = 12'h742;
        4'd12: pb_c = 12'hC33;
        4'd13: pb_c = `C_STN_BODY;
        4'd14: pb_c = 12'h7BF;
        default: pb_c = `C_OUTLINE;
        endcase
    end

    // cursor: dashed, blinking frame round the selected tile (PLAY only)
    wire cur_tile = (x[9:5] == cur_col) && (fy[8:5] == cur_row) && field;
    wire cur_edge = lx < 3 || lx >= 29 || ly < 3 || ly >= 29;
    wire [4:0] dash = lx + ly;
    wire cur_px = (state == `ST_PLAY) && cur_tile && cur_edge && dash[2] && !frame[3];

    // river (rows 11-12) and grass
    wire [9:0] wave_x = x + {2'd0, frame};
    wire river = (y >= 416);
    wire sand  = (y < 420);
    wire wave  = (y[3:0] == 4'd9 || y[3:0] == 4'd10) && (wave_x[5:0] < 18) && (y >= 424);
    wire chk   = x[5] ^ fy[5];

    reg [11:0] c;
    always @* begin
        if (hud_on)                                c = hud_rgb;
        else if (!field)                           c = `C_HUD_BG;
        else if (cur_px)                           c = `C_YELLOW;
        else if (tr_hit && sa_q != 0 && !tr_blink) c = pa_c;
        else if (shp_in && sb_q != 0)              c = pb_c;
        else if (stn_in)                           c = stn_edge ? `C_OUTLINE : (stn_roof ? stn_c : `C_STN_BODY);
        else if (tun_in)                           c = tun_edge ? `C_OUTLINE : `C_TUNNEL;
        else if ((tree_in || house_in) && sb_q != 0) c = pb_c;
        else if (lamp_in)                          c = lamp_edge ? `C_OUTLINE : (p_set ? `C_LAMP_TURN : `C_LAMP_STR);
        else if (pt_glow || ext_glow)              c = rail_px ? `C_RAIL_ON : `C_YELLOW;
        else if (pt_cut)                           c = slp_px ? `C_SLP_DIM : (chk ? `C_GRASS_B : `C_GRASS_A);
        else if (rail_px)                          c = `C_RAIL;
        else if (slp_px)                           c = `C_SLEEPER;
        else if (river)                            c = sand ? `C_SAND : (wave ? `C_WAVE : `C_RIVER);
        else                                       c = chk ? `C_GRASS_B : `C_GRASS_A;
    end
    wire [11:0] c_out = (hud_dim && !hud_on) ? ((c >> 1) & 12'h777) : c;

    // ---------------------------------------------------------------- output
    reg [11:0] rgb_q = 0;
    reg        hs_q = 1, vs_q = 1;
    always @(posedge clk) begin
        if (pix_ce) begin
            rgb_q <= video_on ? c_out : 12'h000;
            hs_q  <= hsync;
            vs_q  <= vsync;
        end
    end
    assign vga_r  = rgb_q[11:8];
    assign vga_g  = rgb_q[7:4];
    assign vga_b  = rgb_q[3:0];
    assign vga_hs = hs_q;
    assign vga_vs = vs_q;

endmodule

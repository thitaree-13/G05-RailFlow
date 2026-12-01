// ============================================================================
// control_unit.v  --  cursor and point / gate control  (owner: Napassanan)
// R-30 BTNU/BTND/BTNL/BTNR move the cursor to the nearest control item in that
//      direction (cost = distance along the direction + 2 x sideways distance,
//      ties -> lowest item index; nothing in that direction -> cursor stays)
// R-31 BTNC on a point toggles it, unless a train is on that tile
// R-32 BTNC on an entry (level 3) releases the train waiting there
// Works in PLAY only. A move scans every item through ctl_idx: n_ctl + 1 clocks.
// ============================================================================
`include "railflow_pkg.vh"

module control_unit (
    input  wire         clk,
    input  wire         rst,
    input  wire [2:0]   state,
    input  wire [4:0]   btn_p,
    input  wire         lvl_load_p,
    input  wire [3:0]   hdr_n_ctl,
    input  wire [16:0]  ctl_item,    // {trunk[1:0], turn, kind, id[3:0], col[4:0], row[3:0]}
    input  wire [5:0]   trn_active,
    input  wire [59:0]  trn_x,
    input  wire [53:0]  trn_y,
    input  wire [5:0]   trn_wait,
    output wire [3:0]   ctl_idx,
    output wire [4:0]   cur_col,
    output wire [3:0]   cur_row,
    output wire         cur_pt,      // cursor is on a point (not an entry)
    output wire [1:0]   cur_live,    // side the cursor's point is set to (for the long glow)
    output wire [15:0]  point_state,
    output wire [3:0]   gate_release_p
);
    localparam S_IDLE = 2'd0, S_SCAN = 2'd1, S_LOAD = 2'd2;

    reg [1:0]  fsm = S_IDLE;
    reg [3:0]  idx = 0;                // cursor item
    reg [3:0]  si  = 0;                // item being read
    reg [1:0]  mdir = 0;               // direction of the move (D_N/E/S/W)
    reg [3:0]  best = 0;
    reg [5:0]  best_cost = 0;
    reg        found = 0;
    reg [16:0] cur = 0;                // cursor item word
    reg [15:0] pts = 0;
    reg [3:0]  rel = 0;

    // cursor item fields
    wire [1:0] c_trunk = cur[16:15];
    wire       c_turn  = cur[14];
    wire       c_kind  = cur[13];
    wire [3:0] c_id    = cur[12:9];
    wire [4:0] c_col   = cur[8:4];
    wire [3:0] c_row   = cur[3:0];
    wire       play    = (state == `ST_PLAY) && (hdr_n_ctl != 0);

    // ---- candidate item (si) against the cursor, unsigned arithmetic only
    wire [4:0] i_col = ctl_item[8:4];
    wire [3:0] i_row = ctl_item[3:0];
    wire       right = i_col > c_col, left = i_col < c_col;
    wire       down  = i_row > c_row, up   = i_row < c_row;
    wire [4:0] dcol  = right ? i_col - c_col : c_col - i_col;
    wire [3:0] drow  = down  ? i_row - c_row : c_row - i_row;
    reg        ok;
    reg  [5:0] cost;
    always @* begin
        case (mdir)
        `D_N: begin ok = up;    cost = {2'd0, drow} + {dcol, 1'b0}; end
        `D_S: begin ok = down;  cost = {2'd0, drow} + {dcol, 1'b0}; end
        `D_E: begin ok = right; cost = {1'b0, dcol} + {1'b0, drow, 1'b0}; end
        default: begin ok = left; cost = {1'b0, dcol} + {1'b0, drow, 1'b0}; end
        endcase
    end

    // ---- a train on the cursor tile locks the point
    reg busy;
    integer i;
    reg [9:0] tx;
    reg [8:0] ty;
    always @* begin
        busy = 0;
        for (i = 0; i < 6; i = i + 1) begin
            tx = trn_x[i*10 +: 10];
            ty = trn_y[i*9 +: 9] - 9'd64;
            if (trn_active[i] && tx[9:5] == c_col && ty[8:5] == c_row)
                busy = 1;
        end
    end

    // ---- which button: one move per pulse, U/D/L/R
    wire       mv   = btn_p[`B_U] | btn_p[`B_D] | btn_p[`B_L] | btn_p[`B_R];
    wire [1:0] mv_d = btn_p[`B_U] ? `D_N : btn_p[`B_D] ? `D_S : btn_p[`B_R] ? `D_E : `D_W;

    always @(posedge clk) begin
        rel <= 0;
        if (rst) begin
            fsm <= S_IDLE; idx <= 0; si <= 0; pts <= 0; cur <= 0; best <= 0;
        end else if (lvl_load_p) begin
            idx <= 0; si <= 0; pts <= 0; best <= 0;
            fsm <= S_LOAD;                       // read item 0 next clock
        end else begin
            case (fsm)
            S_IDLE: begin
                if (play && mv) begin
                    mdir  <= mv_d;
                    si    <= 0;
                    found <= 0;
                    best  <= idx;
                    fsm   <= S_SCAN;
                end else if (play && btn_p[`B_C]) begin
                    if (c_kind == 0) begin
                        if (!busy) pts[c_id] <= ~pts[c_id];
                    end else begin
                        rel[c_id[1:0]] <= 1;
                    end
                end
            end
            S_SCAN: begin
                if (si != idx && ok && (!found || cost < best_cost)) begin
                    found     <= 1;
                    best      <= si;
                    best_cost <= cost;
                end
                if (si == hdr_n_ctl - 1) fsm <= S_LOAD;
                else                      si <= si + 1;
            end
            S_LOAD: begin                        // ctl_idx = best (or 0 after a level load)
                cur <= ctl_item;
                idx <= best;
                fsm <= S_IDLE;
            end
            default: fsm <= S_IDLE;
            endcase
        end
    end

    // ---- live side of the cursor's point (same rule as renderer / train_ctrl)
    wire [1:0] p_str = c_trunk ^ 2'd2;
    wire [1:0] p_div = (c_trunk ^ 2'd2) + (c_turn ? 2'd1 : 2'd3);

    assign ctl_idx        = (fsm == S_SCAN) ? si : (fsm == S_LOAD) ? best : idx;
    assign cur_col        = c_col;
    assign cur_row        = c_row;
    assign cur_pt         = (c_kind == 0) && (hdr_n_ctl != 0);
    assign cur_live       = pts[c_id] ? p_div : p_str;
    assign point_state    = pts;
    assign gate_release_p = rel;

endmodule

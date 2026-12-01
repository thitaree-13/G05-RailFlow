// ============================================================================
// train_ctrl.v  --  6 train slots: spawn, wait at the entry, move, turn, arrive
// Owner : Nattaya    Task: T-24    Requirements: R-11 (data), R-32
// Spec  : RailFlow - Spec: Design ("Track model" tile table)
//
// Once per step_ce a small FSM walks the slots:
//   KILL   remove slots in kill_mask (crash / arrived, from event_detect)
//   SPAWN  take spawn_req if a slot is free and nothing is within 32 px of
//          the entry; the new train waits there if the level is gated
//   ADDR   slot i: off-centre -> move straight; on a tile centre -> the
//          tile under it is being read (rb_col/rb_row follow slot i)
//   DEC    tile word ready: pick the new heading (curve / point / station)
//          and move 1 px (express 2 px)
// A train only changes heading at a tile centre (x[4:0] = 16, y[4:0] = 16).
// Trains start on a centre and move 1 or 2 px, so they always hit it.
// ============================================================================
`include "railflow_pkg.vh"

module train_ctrl (
    input  wire         clk,
    input  wire         rst,
    input  wire         step_ce,
    input  wire         lvl_load_p,
    input  wire         spawn_req,
    input  wire [1:0]   spawn_ent,
    input  wire [2:0]   spawn_dst,
    input  wire         spawn_exp,
    input  wire [43:0]  ent_info,
    input  wire [11:0]  rb_tile,
    input  wire [15:0]  point_state,
    input  wire [3:0]   gate_release_p,
    input  wire         hdr_gated,
    input  wire [5:0]   kill_mask,
    output wire [4:0]   rb_col,
    output wire [3:0]   rb_row,
    output wire         spawn_ack,
    output wire [5:0]   trn_active,
    output wire [5:0]   trn_wait,
    output wire [5:0]   trn_exp,
    output wire [59:0]  trn_x,       // slot i at [i*10 +: 10], pixel centre
    output wire [53:0]  trn_y,       // slot i at [i*9 +: 9]
    output wire [11:0]  trn_dir,     // slot i at [i*2 +: 2]
    output wire [17:0]  trn_dst,     // slot i at [i*3 +: 3]
    output wire [5:0]   trn_arrive,
    output wire [17:0]  trn_stn      // station id reached, slot i at [i*3 +: 3]
);
    localparam S_IDLE = 3'd0, S_KILL = 3'd1, S_SPAWN = 3'd2, S_ADDR = 3'd3, S_DEC = 3'd4;

    reg [2:0]  fsm = S_IDLE;
    reg [2:0]  si = 0;                       // slot being processed
    reg [5:0]  act = 0, wt = 0, ex = 0, arr = 0;
    reg [59:0] xs = 0;
    reg [53:0] ys = 0;
    reg [11:0] ds = 0;
    reg [17:0] dst = 0, stn = 0;
    reg [11:0] eo = 0;                       // entry each slot came from
    reg        ack = 0;

    // ---- the slot being processed ----
    wire [9:0] cx = xs[si*10 +: 10];
    wire [8:0] cy = ys[si*9 +: 9];
    wire [1:0] cd = ds[si*2 +: 2];
    wire       c_run = act[si] && !wt[si] && !arr[si];
    wire       at_centre = (cx[4:0] == 5'd16) && (cy[4:0] == 5'd16);
    wire [8:0] cy_f = cy - 9'd64;            // y inside the field
    assign rb_col = cx[9:5];
    assign rb_row = cy_f[8:5];

    // ---- tile decision for the slot being processed ----
    wire [3:0] t_type = rb_tile[11:8];
    wire [1:0] t_dir  = rb_tile[7:6];
    wire       t_turn = rb_tile[5];
    wire [3:0] t_id   = rb_tile[3:0];
    wire [1:0] came   = cd ^ 2'd2;            // side the train came in through
    reg  [1:0] nd;                            // new heading
    reg        stop;                          // reached a station (or bad tile)
    always @* begin
        nd   = cd;
        stop = 0;
        case (t_type)
        `T_NE: nd = (came == `D_N) ? `D_E : `D_N;
        `T_NW: nd = (came == `D_N) ? `D_W : `D_N;
        `T_SE: nd = (came == `D_S) ? `D_E : `D_S;
        `T_SW: nd = (came == `D_S) ? `D_W : `D_S;
        `T_POINT: begin
            if (came == t_dir)                // from the trunk: straight or diverge
                nd = point_state[t_id] ? (t_turn ? cd + 2'd1 : cd + 2'd3) : cd;
            else                              // from a branch: always to the trunk
                nd = t_dir;
        end
        `T_STATION: stop = 1;
        `T_EMPTY:   stop = 1;
        default:    nd = cd;                  // straight, crossing, entry
        endcase
    end

    // ---- position after moving one step with heading h ----
    wire [9:0] spd = ex[si] ? 10'd2 : 10'd1;
    wire [1:0] mv_d = (fsm == S_DEC) ? nd : cd;
    wire [9:0] mx = (mv_d == `D_E) ? cx + spd : (mv_d == `D_W) ? cx - spd : cx;
    wire [8:0] my = (mv_d == `D_S) ? cy + spd[8:0] : (mv_d == `D_N) ? cy - spd[8:0] : cy;

    // ---- spawn: free slot and empty entry ----
    wire [10:0] e_inf = ent_info[spawn_ent*11 +: 11];
    wire [9:0]  e_x = {e_inf[10:6], 5'd16};
    wire [8:0]  e_y = {e_inf[5:2], 5'd16} + 9'd64;
    reg  [2:0]  free_i;
    reg         free_ok;
    reg         ent_busy;
    integer i;
    reg [9:0] ax;
    reg [8:0] ay;
    always @* begin
        free_ok = 0;
        free_i  = 0;
        ent_busy = 0;
        for (i = 0; i < 6; i = i + 1) begin
            if (!act[i] && !free_ok) begin       // lowest free slot
                free_ok = 1;
                free_i  = i;
            end
            ax = xs[i*10 +: 10];
            ay = ys[i*9 +: 9];
            if (act[i] && ((ax > e_x) ? ax - e_x : e_x - ax) < `CRASH_DIST
                       && ((ay > e_y) ? ay - e_y : e_y - ay) < `CRASH_DIST)
                ent_busy = 1;
        end
    end

    // ---- gate release: clear "waiting" for trains at that entry ----
    reg [5:0] rel;
    integer j;
    always @* begin
        for (j = 0; j < 6; j = j + 1)
            rel[j] = wt[j] && gate_release_p[eo[j*2 +: 2]];
    end

    always @(posedge clk) begin
        ack <= 0;
        if (rst || lvl_load_p) begin
            fsm <= S_IDLE;
            act <= 0;
            wt  <= 0;
            arr <= 0;
            si  <= 0;
        end else begin
            wt <= wt & ~rel;
            case (fsm)
            S_IDLE:
                if (step_ce) fsm <= S_KILL;
            S_KILL: begin
                act <= act & ~kill_mask;
                arr <= arr & ~kill_mask;
                fsm <= S_SPAWN;
            end
            S_SPAWN: begin
                if (spawn_req && free_ok && !ent_busy) begin
                    act[free_i] <= 1;
                    wt[free_i]  <= hdr_gated;
                    ex[free_i]  <= spawn_exp;
                    arr[free_i] <= 0;
                    xs[free_i*10 +: 10] <= e_x;
                    ys[free_i*9 +: 9]   <= e_y;
                    ds[free_i*2 +: 2]   <= e_inf[1:0];
                    dst[free_i*3 +: 3]  <= spawn_dst;
                    eo[free_i*2 +: 2]   <= spawn_ent;
                    ack <= 1;
                end
                si  <= 0;
                fsm <= S_ADDR;
            end
            S_ADDR: begin
                if (c_run && at_centre) begin
                    fsm <= S_DEC;                // tile word arrives next clock
                end else begin
                    if (c_run) begin
                        xs[si*10 +: 10] <= mx;
                        ys[si*9 +: 9]   <= my;
                    end
                    si  <= si + 1;
                    fsm <= (si == 5) ? S_IDLE : S_ADDR;
                end
            end
            S_DEC: begin
                if (stop) begin
                    arr[si] <= 1;
                    stn[si*3 +: 3] <= (t_type == `T_STATION) ? t_id[2:0] : 3'd7;
                end else begin
                    ds[si*2 +: 2]   <= nd;
                    xs[si*10 +: 10] <= mx;
                    ys[si*9 +: 9]   <= my;
                end
                si  <= si + 1;
                fsm <= (si == 5) ? S_IDLE : S_ADDR;
            end
            default: fsm <= S_IDLE;
            endcase
        end
    end

    assign spawn_ack  = ack;
    assign trn_active = act;
    assign trn_wait   = wt;
    assign trn_exp    = ex;
    assign trn_x      = xs;
    assign trn_y      = ys;
    assign trn_dir    = ds;
    assign trn_dst    = dst;
    assign trn_arrive = arr;
    assign trn_stn    = stn;

endmodule

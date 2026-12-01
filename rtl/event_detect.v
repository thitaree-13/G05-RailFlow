// ============================================================================
// event_detect.v  --  crashes, arrivals, end of level
// Owner : Napassanan    Task: T-31    Requirements: R-22..R-24, R-26 (all done)
//
// On every step_ce (using the positions train_ctrl finished one step ago):
//   * crash: any two active trains with |dx| < CRASH_DIST and |dy| < CRASH_DIST
//     (15 pairs). Both go into kill_mask; one crash_p however many pairs.
//   * arrival: trn_arrive[i] -> kill_mask[i]; right colour -> arrive_ok_p,
//     wrong -> arrive_bad_p. Several arrivals in one step are queued and sent
//     one pulse per clock so score_unit never misses one.
// all_done = no train left to spawn and none on the map.
// ============================================================================
`include "railflow_pkg.vh"

module event_detect (
    input  wire         clk,
    input  wire         rst,
    input  wire         step_ce,
    input  wire         lvl_load_p,
    input  wire [5:0]   trn_active,
    input  wire [59:0]  trn_x,
    input  wire [53:0]  trn_y,
    input  wire [17:0]  trn_dst,
    input  wire [5:0]   trn_arrive,
    input  wire [17:0]  trn_stn,
    input  wire [4:0]   trains_left,
    output wire [5:0]   kill_mask,
    output wire         crash_p,
    output wire         arrive_ok_p,
    output wire         arrive_bad_p,
    output wire         all_done
);
    // ---- combinational checks ----
    reg [5:0] hit;        // train is in a crash
    reg [2:0] n_ok, n_bad;
    integer a, b;
    reg [9:0] xa, xb;
    reg [8:0] ya, yb;
    always @* begin
        hit   = 0;
        n_ok  = 0;
        n_bad = 0;
        for (a = 0; a < 6; a = a + 1) begin
            xa = trn_x[a*10 +: 10];
            ya = trn_y[a*9 +: 9];
            for (b = a + 1; b < 6; b = b + 1) begin
                xb = trn_x[b*10 +: 10];
                yb = trn_y[b*9 +: 9];
                if (trn_active[a] && trn_active[b]
                    && ((xa > xb) ? xa - xb : xb - xa) < `CRASH_DIST
                    && ((ya > yb) ? ya - yb : yb - ya) < `CRASH_DIST) begin
                    hit[a] = 1;
                    hit[b] = 1;
                end
            end
            if (trn_active[a] && trn_arrive[a] && !hit[a]) begin
                if (trn_stn[a*3 +: 3] == trn_dst[a*3 +: 3]) n_ok = n_ok + 1;
                else                                         n_bad = n_bad + 1;
            end
        end
    end

    // ---- registered outputs ----
    reg [5:0] kill = 0;
    reg       crash = 0;
    reg [2:0] q_ok = 0, q_bad = 0;     // queued arrival pulses
    reg       ok_r = 0, bad_r = 0;

    always @(posedge clk) begin
        crash <= 0;
        ok_r  <= 0;
        bad_r <= 0;
        if (rst || lvl_load_p) begin
            kill  <= 0;
            q_ok  <= 0;
            q_bad <= 0;
        end else if (step_ce) begin
            kill  <= hit | (trn_arrive & trn_active);
            crash <= (hit != 0);
            q_ok  <= q_ok + n_ok;
            q_bad <= q_bad + n_bad;
        end else begin
            if (q_ok != 0) begin
                ok_r <= 1;
                q_ok <= q_ok - 1;
            end else if (q_bad != 0) begin
                bad_r <= 1;
                q_bad <= q_bad - 1;
            end
        end
    end

    assign kill_mask    = kill;
    assign crash_p      = crash;
    assign arrive_ok_p  = ok_r;
    assign arrive_bad_p = bad_r;
    assign all_done     = (trains_left == 0) && (trn_active == 0);

endmodule

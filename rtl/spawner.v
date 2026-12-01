// ============================================================================
// spawner.v  --  which train comes next, and when
// Owner : Nattaya    Task: T-23    Requirements: R-15, R-16, R-20, R-21
//
// * 16-bit LFSR (x^16 + x^14 + x^13 + x^11 + 1) steps every clock, so the
//   value at the moment BTNC is pressed differs every game -> random order
// * a queue of 3 upcoming trains {entry, destination, express}; a candidate
//   is drawn from the LFSR and kept only if entry <= n_ent-1 and dest < n_stn
//   (rejection, no % operator); an empty queue slot is refilled each clock
// * every hdr_gap x 30 steps (hdr_gap is in half-seconds) the head of the
//   queue is offered to train_ctrl (spawn_req) until it is taken (spawn_ack)
// * trains_left = trains not yet sent out (R-15); next_info = queue[0..1] (R-16)
// ============================================================================
`include "railflow_pkg.vh"

module spawner (
    input  wire         clk,
    input  wire         rst,
    input  wire         step_ce,
    input  wire         lvl_load_p,
    input  wire [4:0]   hdr_trains,
    input  wire [3:0]   hdr_gap,
    input  wire [2:0]   hdr_n_stn,
    input  wire [1:0]   hdr_n_ent,
    input  wire         hdr_express,
    input  wire [43:0]  ent_info,    // not needed: entries are picked by index
    input  wire         spawn_ack,
    output wire         spawn_req,
    output wire [1:0]   spawn_ent,
    output wire [2:0]   spawn_dst,
    output wire         spawn_exp,
    output wire [4:0]   trains_left,
    output wire [13:0]  next_info    // 2 x {valid, ent[1:0], dst[2:0], exp}
);
    reg [15:0] lfsr = 16'hACE1;
    always @(posedge clk)
        lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};

    // queue: q[k] = {ent[1:0], dst[2:0], exp}; qv[k] = valid
    reg [5:0] q0 = 0, q1 = 0, q2 = 0;
    reg [2:0] qv = 0;
    reg [4:0] left = 0;      // trains not yet spawned (queue included)
    reg [4:0] to_gen = 0;    // trains not yet put in the queue
    reg [8:0] gap = 0;       // steps until the next train may leave

    // candidate from the LFSR
    wire [1:0] c_ent = lfsr[1:0];
    wire [2:0] c_dst = lfsr[9:7];
    wire       c_exp = hdr_express && (lfsr[15:14] == 2'b00);   // 1 in 4 (bits far from the others)
    wire       c_ok  = (c_ent <= hdr_n_ent) && (c_dst < hdr_n_stn);
    wire [5:0] cand  = {c_ent, c_dst, c_exp};

    wire take = spawn_ack && qv[0];

    always @(posedge clk) begin
        if (rst || lvl_load_p) begin
            qv     <= 0;
            left   <= rst ? 5'd0 : hdr_trains;
            to_gen <= rst ? 5'd0 : hdr_trains;
            gap    <= 9'd30;                 // first train after 0.5 s
        end else begin
            if (step_ce && gap != 0)
                gap <= gap - 1;
            if (take) begin
                // shift the queue
                q0   <= q1;
                q1   <= q2;
                qv   <= {1'b0, qv[2:1]};
                left <= left - 1;
                gap  <= {hdr_gap, 5'd0} - {hdr_gap, 1'b0};   // hdr_gap x 30
            end else if (to_gen != 0 && c_ok && !(qv[0] && qv[1] && qv[2])) begin
                // refill the first empty slot
                if (!qv[0]) begin q0 <= cand; qv[0] <= 1; end
                else if (!qv[1]) begin q1 <= cand; qv[1] <= 1; end
                else begin q2 <= cand; qv[2] <= 1; end
                to_gen <= to_gen - 1;
            end
        end
    end

    assign spawn_req   = qv[0] && (gap == 0);
    assign spawn_ent   = q0[5:4];
    assign spawn_dst   = q0[3:1];
    assign spawn_exp   = q0[0];
    assign trains_left = left;
    assign next_info   = {qv[1], q1, qv[0], q0};

endmodule

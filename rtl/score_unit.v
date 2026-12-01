// ============================================================================
// score_unit.v  --  total score
// Owner : Thitaree    Task: T-13    Requirements: R-22, R-23, R-26
//
//   right station  +100        wrong station  -50 (never below 0)
//   level clear    + time_left x 10 + hearts x 100
//   new game       score = 0    (score carries over between levels)
// x10 is (t << 3) + (t << 1) and x100 is (h << 6) + (h << 5) + (h << 2): no multiplier.
// ============================================================================
`include "railflow_pkg.vh"

module score_unit (
    input  wire         clk,
    input  wire         rst,
    input  wire         new_game_p,
    input  wire         lvl_load_p,  // level (re)start: remember the score
    input  wire         restore_p,   // TRY AGAIN: score back to the level start
    input  wire         arrive_ok_p,
    input  wire         arrive_bad_p,
    input  wire         clear_p,
    input  wire [7:0]   time_left,
    input  wire [1:0]   hearts,
    input  wire         in_end,      // state == END: the run's score is final for now
    output wire [26:0]  score,       // 0..99,999,999
    output wire [26:0]  best         // best END score since power-up (CPU_RESET keeps it)
);
    localparam MAX_SCORE = 27'd99_999_999;

    reg [26:0] sc = 0;
    reg [26:0] sc_start = 0;         // score when the current level started
    reg [26:0] bs = 0;               // no reset on purpose: kept until the FPGA is reconfigured

    wire [26:0] t10  = ({19'd0, time_left} << 3) + ({19'd0, time_left} << 1);
    wire [26:0] h100 = ({25'd0, hearts} << 6) + ({25'd0, hearts} << 5) + ({25'd0, hearts} << 2);
    wire [27:0] plus = {1'b0, sc} + (arrive_ok_p ? 28'd100 : 28'd0) + (clear_p ? {1'b0, t10} + {1'b0, h100} : 28'd0);
    wire [27:0] minus = arrive_bad_p ? 28'd50 : 28'd0;
    wire [27:0] next = (plus < minus) ? 28'd0 : plus - minus;

    always @(posedge clk) begin
        if (rst || new_game_p) begin
            sc       <= 0;
            sc_start <= 0;
        end else if (restore_p)
            sc <= sc_start;
        else if (lvl_load_p)
            sc_start <= sc;
        else if (arrive_ok_p || arrive_bad_p || clear_p)
            sc <= (next > {1'b0, MAX_SCORE}) ? MAX_SCORE : next[26:0];
    end

    always @(posedge clk)
        if (in_end && sc > bs) bs <= sc;

    assign score = sc;
    assign best  = bs;

endmodule

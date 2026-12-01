// ============================================================================
// sevenseg.v  --  score on the 8-digit 7-segment display
// Owner : Thitaree    Task: T-14    Requirements: R-17
//
// 1. double dabble, one bit per clock: 27 clocks turn the binary score into
//    8 BCD digits; it restarts every time it finishes, so the display follows
//    the score within a fraction of a microsecond
// 2. scan: one digit at a time, digit = cnt[SCAN_BIT+2:SCAN_BIT]
//    (SCAN_BIT = 16 -> each digit 0.65 ms, whole display ~190 Hz)
// 3. leading zeros are blank, a score of 0 shows "0"
// All outputs are active-low, seg = {CG,CF,CE,CD,CC,CB,CA}.
// ============================================================================
`include "railflow_pkg.vh"

module sevenseg #(
    parameter SCAN_BIT = 16
) (
    input  wire         clk,
    input  wire         rst,
    input  wire [26:0]  score,
    output wire [7:0]   an,
    output wire [6:0]   seg,
    output wire         dp
);
    // ---------------- binary -> BCD (shift-and-add-3) ----------------
    reg [26:0] bin = 0;
    reg [31:0] work = 0;
    reg [4:0]  bitn = 0;
    reg [31:0] bcd = 0;          // finished result, digit i at [4i+3:4i]

    // add 3 to every BCD digit that is 5 or more, then shift left with the next bit
    wire [31:0] adj;
    assign adj[3:0]   = (work[3:0]   >= 5) ? work[3:0]   + 4'd3 : work[3:0];
    assign adj[7:4]   = (work[7:4]   >= 5) ? work[7:4]   + 4'd3 : work[7:4];
    assign adj[11:8]  = (work[11:8]  >= 5) ? work[11:8]  + 4'd3 : work[11:8];
    assign adj[15:12] = (work[15:12] >= 5) ? work[15:12] + 4'd3 : work[15:12];
    assign adj[19:16] = (work[19:16] >= 5) ? work[19:16] + 4'd3 : work[19:16];
    assign adj[23:20] = (work[23:20] >= 5) ? work[23:20] + 4'd3 : work[23:20];
    assign adj[27:24] = (work[27:24] >= 5) ? work[27:24] + 4'd3 : work[27:24];
    assign adj[31:28] = (work[31:28] >= 5) ? work[31:28] + 4'd3 : work[31:28];

    always @(posedge clk) begin
        if (rst) begin
            bitn <= 0;
            work <= 0;
            bin  <= 0;
            bcd  <= 0;
        end else if (bitn == 0) begin
            bin  <= score;            // start a new conversion
            work <= 0;
            bitn <= 27;
        end else begin
            work <= {adj[30:0], bin[26]};
            bin  <= {bin[25:0], 1'b0};
            bitn <= bitn - 1;
            if (bitn == 1) bcd <= {adj[30:0], bin[26]};
        end
    end

    // ---------------- scan ----------------
    reg [SCAN_BIT+2:0] cnt = 0;
    always @(posedge clk) cnt <= cnt + 1;
    wire [2:0] di = cnt[SCAN_BIT+2:SCAN_BIT];

    wire [3:0] digit = bcd[di*4 +: 4];

    // digit i is blank if it and every higher digit are 0 (digit 0 always shows)
    reg blank;
    integer k;
    always @* begin
        blank = (di != 0);
        for (k = 1; k < 8; k = k + 1)
            if (k >= di && bcd[k*4 +: 4] != 0) blank = 0;
    end

    reg [6:0] seg_on;           // 1 = segment lit, {g,f,e,d,c,b,a}
    always @* begin
        case (digit)
        4'd0: seg_on = 7'b0111111;
        4'd1: seg_on = 7'b0000110;
        4'd2: seg_on = 7'b1011011;
        4'd3: seg_on = 7'b1001111;
        4'd4: seg_on = 7'b1100110;
        4'd5: seg_on = 7'b1101101;
        4'd6: seg_on = 7'b1111101;
        4'd7: seg_on = 7'b0000111;
        4'd8: seg_on = 7'b1111111;
        4'd9: seg_on = 7'b1101111;
        default: seg_on = 7'b1000000;
        endcase
    end

    assign an  = blank ? 8'hFF : ~(8'd1 << di);
    assign seg = blank ? 7'h7F : ~seg_on;
    assign dp  = 1'b1;

endmodule

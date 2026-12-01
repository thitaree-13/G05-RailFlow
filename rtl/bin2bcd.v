// ============================================================================
// bin2bcd.v  --  27-bit binary -> 8 BCD digits, sequential double dabble
// (owner: Thitaree)  R-17, R-34: score and best score as digits for the screen
// A new conversion starts every 28 clocks; bcd holds the last finished result.
// ============================================================================
module bin2bcd (
    input  wire         clk,
    input  wire         rst,
    input  wire [26:0]  bin_in,
    output wire [31:0]  bcd          // digit i at [4i+3:4i]
);
    reg [26:0] bin = 0;
    reg [31:0] work = 0;
    reg [4:0]  bitn = 0;
    reg [31:0] res = 0;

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
            bitn <= 0; work <= 0; bin <= 0; res <= 0;
        end else if (bitn == 0) begin
            bin  <= bin_in;
            work <= 0;
            bitn <= 27;
        end else begin
            work <= {adj[30:0], bin[26]};
            bin  <= {bin[25:0], 1'b0};
            bitn <= bitn - 1;
            if (bitn == 1) res <= {adj[30:0], bin[26]};
        end
    end

    assign bcd = res;
endmodule

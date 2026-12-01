// tb_sevenseg.v -- R-17: score in decimal on 8 digits, leading zeros blank
`timescale 1ns/1ps
`include "railflow_pkg.vh"
module tb_sevenseg;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst = 1;
    reg [26:0] score = 0;
    wire [7:0] an;
    wire [6:0] seg;
    wire dp;
    sevenseg #(.SCAN_BIT(1)) dut (.clk(clk), .rst(rst), .score(score), .an(an), .seg(seg), .dp(dp));

    integer errors = 0;
    integer k, i, d, val, lit, t, want_lit, p;
    reg [26:0] tests [0:4];
    initial begin
        tests[0] = 0; tests[1] = 7; tests[2] = 1234; tests[3] = 90005; tests[4] = 99999999;
        @(negedge clk); rst = 0;
        for (t = 0; t < 5; t = t + 1) begin
            score = tests[t];
            repeat (80) @(negedge clk);          // a full conversion is 28 clocks
            val = 0; lit = 0;
            for (k = 0; k < 16; k = k + 1) begin   // one full scan (8 digits x 2 clocks)
                @(negedge clk);
                if (an != 8'hFF) begin
                    case (~seg)
                    7'b0111111: d = 0;  7'b0000110: d = 1;  7'b1011011: d = 2;  7'b1001111: d = 3;
                    7'b1100110: d = 4;  7'b1101101: d = 5;  7'b1111101: d = 6;  7'b0000111: d = 7;
                    7'b1111111: d = 8;  7'b1101111: d = 9;  default: d = 99;
                    endcase
                    p = 1;
                    for (i = 0; i < 8; i = i + 1) begin
                        if (an == ~(8'd1 << i)) val = val + d * p;
                        p = p * 10;
                    end
                    lit = lit + 1;
                end
            end
            want_lit = (tests[t] >= 10000000) ? 8 : (tests[t] >= 10000) ? 5 + (tests[t] >= 100000) + (tests[t] >= 1000000)
                     : (tests[t] >= 1000) ? 4 : (tests[t] >= 100) ? 3 : (tests[t] >= 10) ? 2 : 1;
            if (val != tests[t] * 2 || lit != want_lit * 2) begin
                $display("FAIL R-17 score %0d shown as %0d with %0d lit digits", tests[t], val / 2, lit / 2);
                errors = errors + 1;
            end
        end
        if (dp !== 1) begin $display("FAIL dp should stay off"); errors = errors + 1; end
        if (errors == 0) $display("PASS tb_sevenseg");
        $finish;
    end
endmodule

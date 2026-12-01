// tb_bin2bcd.v -- R-17/R-34: score digits for the screen
`timescale 1ns/1ps
module tb_bin2bcd;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst = 1;
    reg [26:0] v = 0;
    wire [31:0] bcd;
    bin2bcd dut (.clk(clk), .rst(rst), .bin_in(v), .bcd(bcd));
    integer errors = 0, t, x, k, d;
    reg [26:0] vals [0:5];
    initial begin
        vals[0] = 0; vals[1] = 7; vals[2] = 1500; vals[3] = 12345678; vals[4] = 99999999; vals[5] = 1000;
        @(negedge clk); rst = 0;
        for (t = 0; t < 6; t = t + 1) begin
            v = vals[t];
            repeat (60) @(negedge clk);                 // two conversion periods
            x = vals[t];
            for (k = 0; k < 8; k = k + 1) begin
                d = x % 10; x = x / 10;
                if (bcd[k*4 +: 4] != d) begin $display("FAIL %0d: digit %0d is %0d, want %0d", vals[t], k, bcd[k*4 +: 4], d); errors = errors + 1; end
            end
        end
        if (errors == 0) $display("PASS tb_bin2bcd");
        $finish;
    end
endmodule

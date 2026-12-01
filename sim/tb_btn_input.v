// tb_btn_input.v -- R-08: one press (even with contact bounce) = exactly one pulse
`timescale 1ns/1ps
`include "railflow_pkg.vh"
module tb_btn_input;
    reg clk = 0;
    always #5 clk = ~clk;
    reg       rst_n = 0;
    reg [4:0] btn = 0;
    reg       sw = 0, sp = 0;
    wire      rst;
    wire [4:0] btn_p;
    wire      sw_fast, sw_pause;
    btn_input #(.DEBOUNCE_CYCLES(8)) dut (.clk(clk), .rst_n_raw(rst_n), .btn_raw(btn), .sw_raw(sw), .sw_pause_raw(sp),
                                          .rst(rst), .btn_p(btn_p), .sw_fast(sw_fast), .sw_pause(sw_pause));
    integer errors = 0, pulses = 0, n, k;
    initial begin
        repeat (4) @(negedge clk);
        if (rst !== 1) begin $display("FAIL rst should be 1 while CPU_RESETN = 0"); errors = errors + 1; end
        rst_n = 1;
        repeat (4) @(negedge clk);
        if (rst !== 0) begin $display("FAIL rst should drop after CPU_RESETN = 1"); errors = errors + 1; end

        // R-08: press BTNC with 6 bounces, hold 60 clocks, release with bounces
        for (n = 0; n < 2; n = n + 1) begin
            for (k = 0; k < 6; k = k + 1) begin btn[4] = ~btn[4]; @(negedge clk); end
            btn[4] = 1;
            repeat (60) begin @(negedge clk); if (btn_p[4]) pulses = pulses + 1; end
            for (k = 0; k < 6; k = k + 1) begin btn[4] = ~btn[4]; @(negedge clk); if (btn_p[4]) pulses = pulses + 1; end
            btn[4] = 0;
            repeat (40) begin @(negedge clk); if (btn_p[4]) pulses = pulses + 1; end
        end
        if (pulses != 2) begin $display("FAIL R-08 two bouncy presses gave %0d pulses", pulses); errors = errors + 1; end

        // other buttons are independent
        btn[1] = 1;
        repeat (30) @(negedge clk);
        if (btn_p !== 0) begin $display("FAIL pulse should be 1 clock long"); errors = errors + 1; end
        btn[1] = 0;

        sw = 1;
        repeat (3) @(negedge clk);
        if (sw_fast !== 1) begin $display("FAIL SW15 not seen"); errors = errors + 1; end

        // SW14 (pause): sampled like the buttons; a flip is seen within one sample period
        sp = 1; repeat (12) @(negedge clk);
        if (sw_pause !== 1) begin $display("FAIL SW14 not seen"); errors = errors + 1; end

        if (errors == 0) $display("PASS tb_btn_input");
        $finish;
    end
endmodule

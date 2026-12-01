// ============================================================================
// template_tb.v  --  copy this to sim/tb_<module>.v and fill it in.
// Rules (Design: test plan):
//   * self-checking: compare against expected values, never "look at the wave"
//   * print exactly one "PASS tb_<module>" at the end if every check passed,
//     otherwise "FAIL <what went wrong>" lines; always $finish
//   * shrink slow parameters (e.g. DEBOUNCE_CYCLES) so the sim is fast
//   * name each check after the requirement it proves (R-xx)
// ============================================================================
`timescale 1ns/1ps
`include "railflow_pkg.vh"

module tb_template;                       // rename: tb_<module>
    reg clk = 0;
    always #5 clk = ~clk;                 // 100 MHz
    reg rst = 1;

    integer errors = 0;
    task check(input cond, input [8*64-1:0] what);
        begin
            if (!cond) begin
                $display("FAIL %0s at %0t", what, $time);
                errors = errors + 1;
            end
        end
    endtask

    // ---- device under test --------------------------------------------------
    // my_module dut ( .clk(clk), .rst(rst), ... );

    // optional waveform for GTKWave / report screenshots
    initial begin
        $dumpfile("../sim/results/tb_template.vcd");
        $dumpvars(0, tb_template);
    end

    initial begin
        repeat (3) @(posedge clk);
        rst = 0;

        // ---- R-xx: describe the check ---------------------------------------
        // drive inputs, wait, then:
        // check(dut.some_output == 8'd42, "R-xx some_output after start");

        repeat (10) @(posedge clk);
        if (errors == 0) $display("PASS tb_template");
        $finish;
    end
endmodule

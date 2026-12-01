// ============================================================================
// tb_railflow_top_smoke.v  --  smoke test for the whole design (T-02)
// Proves railflow_top compiles with every module and that no board output
// is X/Z after reset. Passes with the stubs; keep it passing as modules land.
// ============================================================================
`timescale 1ns/1ps
`include "railflow_pkg.vh"

module tb_railflow_top_smoke;
    reg clk = 0;
    always #5 clk = ~clk;

    reg cpu_resetn = 0;
    reg btnc = 0, btnu = 0, btnd = 0, btnl = 0, btnr = 0, sw15 = 0;

    wire [3:0] vga_r, vga_g, vga_b;
    wire       vga_hs, vga_vs;
    wire [7:0] an;
    wire       ca, cb, cc, cd, ce, cf, cg, dp;

    railflow_top dut (
        .CLK100MHZ(clk), .CPU_RESETN(cpu_resetn),
        .BTNC(btnc), .BTNU(btnu), .BTND(btnd), .BTNL(btnl), .BTNR(btnr),
        .SW15(sw15), .SW14(1'b0),
        .VGA_R(vga_r), .VGA_G(vga_g), .VGA_B(vga_b), .VGA_HS(vga_hs), .VGA_VS(vga_vs),
        .AN(an), .CA(ca), .CB(cb), .CC(cc), .CD(cd), .CE(ce), .CF(cf), .CG(cg), .DP(dp)
    );

    integer errors = 0;
    integer i;
    initial begin
        repeat (5) @(posedge clk);
        cpu_resetn = 1;
        for (i = 0; i < 5000; i = i + 1) begin
            @(posedge clk);
            if (^{vga_r, vga_g, vga_b, vga_hs, vga_vs, an, ca, cb, cc, cd, ce, cf, cg, dp} === 1'bx) begin
                if (errors < 5) $display("FAIL board output is X/Z at %0t", $time);
                errors = errors + 1;
            end
        end
        if (errors == 0) $display("PASS tb_railflow_top_smoke");
        $finish;
    end
endmodule

// ============================================================================
// vga_sync.v  --  640x480 @ 60 Hz timing from the 100 MHz clock
// Owner : Purapong    Task: T-41    Requirements: R-10
//
// pix_ce is high one clock in four (25 MHz). The counters move on that clock,
// so hcount/vcount stay constant for 4 clocks: the renderer uses those 4
// clocks to read its ROMs. frame_ce / vblank2_ce are 1-clock pulses at the
// start of line V_ACTIVE (480) and V_ACTIVE+20 (500): both inside vertical
// blanking, so game state never changes while a frame is being drawn.
// The timing numbers are parameters so a testbench can use a tiny screen.
// ============================================================================
`include "railflow_pkg.vh"

module vga_sync #(
    parameter H_ACTIVE = 640, H_FP = 16, H_SYNC = 96, H_BP = 48,
    parameter V_ACTIVE = 480, V_FP = 10, V_SYNC = 2,  V_BP = 33
) (
    input  wire         clk,
    input  wire         rst,
    output wire         pix_ce,      // 25 MHz pixel enable
    output wire [9:0]   hcount,      // pixel x
    output wire [9:0]   vcount,      // line y
    output wire         video_on,    // 1 inside the visible area
    output wire         hsync,       // active-low
    output wire         vsync,       // active-low
    output wire         frame_ce,    // pulse at start of line V_ACTIVE
    output wire         vblank2_ce   // pulse at start of line V_ACTIVE+20
);
    localparam H_TOTAL = H_ACTIVE + H_FP + H_SYNC + H_BP;   // 800
    localparam V_TOTAL = V_ACTIVE + V_FP + V_SYNC + V_BP;   // 525

    reg [1:0] div = 0;
    reg [9:0] hc = 0, vc = 0;

    assign pix_ce = (div == 2'd3);

    always @(posedge clk) begin
        if (rst) begin
            div <= 0;
            hc  <= 0;
            vc  <= 0;
        end else begin
            div <= div + 1;
            if (pix_ce) begin
                if (hc == H_TOTAL - 1) begin
                    hc <= 0;
                    vc <= (vc == V_TOTAL - 1) ? 10'd0 : vc + 1;
                end else begin
                    hc <= hc + 1;
                end
            end
        end
    end

    wire line_end = pix_ce && (hc == H_TOTAL - 1);

    assign hcount     = hc;
    assign vcount     = vc;
    assign video_on   = (hc < H_ACTIVE) && (vc < V_ACTIVE);
    assign hsync      = ~((hc >= H_ACTIVE + H_FP) && (hc < H_ACTIVE + H_FP + H_SYNC));
    assign vsync      = ~((vc >= V_ACTIVE + V_FP) && (vc < V_ACTIVE + V_FP + V_SYNC));
    assign frame_ce   = line_end && (vc == V_ACTIVE - 1);
    assign vblank2_ce = line_end && (vc == V_ACTIVE + 19);

endmodule

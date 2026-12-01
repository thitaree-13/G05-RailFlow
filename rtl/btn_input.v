// ============================================================================
// btn_input.v  --  button/switch synchroniser, debouncer and edge detector
// Owner : Purapong    Task: T-40    Requirements: R-08
// Spec  : RailFlow - Spec: Design (Interface table)
//
// * every pin goes through 2 flip-flops (metastability)
// * debounce by sampling: the synchronised buttons are copied into `stable`
//   once every DEBOUNCE_CYCLES clocks (10 ms), so contact bounce shorter
//   than 10 ms is never seen
// * btn_p = 1-clock pulse on the 0->1 edge of `stable`
// * rst   = CPU_RESETN synchronised and inverted (active-high, synchronous)
// ============================================================================
`include "railflow_pkg.vh"

module btn_input #(
    parameter DEBOUNCE_CYCLES = 1_000_000   // 10 ms at 100 MHz; testbenches use a small value
) (
    input  wire         clk,
    input  wire         rst_n_raw,   // CPU_RESETN pin (active-low)
    input  wire [4:0]   btn_raw,     // {BTNC,BTNU,BTND,BTNL,BTNR} pins
    input  wire         sw_raw,      // SW15 pin
    input  wire         sw_pause_raw,// SW14 pin
    output wire         rst,         // synchronous reset, active-high
    output wire [4:0]   btn_p,       // 1-clock press pulses, bit 4..0 = C,U,D,L,R
    output wire         sw_fast,     // SW15 after sync (1 = speed x2)
    output wire         sw_pause     // SW14 after sync + debounce (1 = pause)
);

    reg [4:0]  b_s1 = 0, b_s2 = 0;    // button synchroniser
    reg        sw_s1 = 0, sw_s2 = 0;  // switch synchroniser
    reg        sp_s1 = 0, sp_s2 = 0, sp_st = 0;  // SW14: synchroniser + debounced level
    reg        r_s1 = 0, r_s2 = 0;    // reset synchroniser (0 = in reset)
    reg [4:0]  stable = 0;            // debounced buttons
    reg [4:0]  stable_d = 0;          // previous value, for edge detection
    reg [19:0] tick = 0;              // sampling timer

    always @(posedge clk) begin
        b_s1  <= btn_raw;    b_s2  <= b_s1;
        sw_s1 <= sw_raw;     sw_s2 <= sw_s1;
        sp_s1 <= sw_pause_raw; sp_s2 <= sp_s1;
        r_s1  <= rst_n_raw;  r_s2  <= r_s1;

        if (tick == DEBOUNCE_CYCLES - 1) begin
            tick   <= 0;
            stable <= b_s2;
            sp_st  <= sp_s2;
        end else begin
            tick <= tick + 1;
        end
        stable_d <= stable;
    end

    assign btn_p   = stable & ~stable_d;
    assign sw_fast = sw_s2;
    assign sw_pause = sp_st;
    assign rst     = ~r_s2;

endmodule

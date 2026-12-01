// tb_control_unit.v -- R-30 cursor moves to the nearest item in the pressed direction,
// R-31 BTNC toggles a point (locked under a train), R-32 BTNC on an entry releases its train
// Items (col,row):  0 point P0 (6,3) trunk W turn R    1 point P1 (12,3) trunk W turn L
//                   2 point P2 (9,6)  trunk W turn L   3 point P3 (14,6) trunk W turn R
//                   4 entry E1 (0,9)
// cost = distance along the direction + 2 x sideways distance (ties -> lower index)
`timescale 1ns/1ps
`include "railflow_pkg.vh"
module tb_control_unit;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst = 1, load = 0;
    reg [2:0] state = `ST_MENU;
    reg [4:0] btn = 0;
    reg [5:0] act = 0, wt = 0;
    reg [59:0] tx = 0;
    reg [53:0] ty = 0;
    wire [3:0] idx;
    wire [4:0] ccol;
    wire [3:0] crow;
    wire cpt;
    wire [1:0] clive;
    wire [15:0] pts;
    wire [3:0] gate;
    //                          trunk  turn  kind  id     col     row
    wire [16:0] item = (idx == 0) ? {2'd3, 1'b1, 1'b0, 4'd0, 5'd6,  4'd3} :
                       (idx == 1) ? {2'd3, 1'b0, 1'b0, 4'd1, 5'd12, 4'd3} :
                       (idx == 2) ? {2'd3, 1'b0, 1'b0, 4'd2, 5'd9,  4'd6} :
                       (idx == 3) ? {2'd3, 1'b1, 1'b0, 4'd3, 5'd14, 4'd6} :
                       (idx == 4) ? {2'd0, 1'b0, 1'b1, 4'd1, 5'd0,  4'd9} : 17'd0;
    control_unit dut (.clk(clk), .rst(rst), .state(state), .btn_p(btn), .lvl_load_p(load), .hdr_n_ctl(4'd5),
                      .ctl_item(item), .trn_active(act), .trn_x(tx), .trn_y(ty), .trn_wait(wt),
                      .ctl_idx(idx), .cur_col(ccol), .cur_row(crow), .cur_pt(cpt), .cur_live(clive),
                      .point_state(pts), .gate_release_p(gate));
    integer errors = 0, gates = 0;
    always @(posedge clk) if (gate[1]) gates = gates + 1;

    initial begin
        @(negedge clk); rst = 0;
        load = 1; @(negedge clk); load = 0; repeat (3) @(negedge clk);
        if (ccol != 6 || crow != 3 || !cpt) begin $display("FAIL level load: cursor at (%0d,%0d), want item 0 (6,3)", ccol, crow); errors = errors + 1; end
        if (clive != `D_E) begin $display("FAIL P0 straight should be live E (%0d)", clive); errors = errors + 1; end

        // outside PLAY nothing moves
        btn = 5'b00001; @(negedge clk); btn = 0; repeat (10) @(negedge clk);
        if (ccol != 6) begin $display("FAIL cursor moved outside PLAY"); errors = errors + 1; end
        state = `ST_PLAY;

        btn = 5'b00001; @(negedge clk); btn = 0; repeat (10) @(negedge clk);       // R
        if (ccol != 12 || crow != 3) begin $display("FAIL R-30 R from (6,3) -> (12,3), got (%0d,%0d)", ccol, crow); errors = errors + 1; end
        btn = 5'b00100; @(negedge clk); btn = 0; repeat (10) @(negedge clk);       // D
        if (ccol != 14 || crow != 6) begin $display("FAIL R-30 D from (12,3) -> (14,6), got (%0d,%0d)", ccol, crow); errors = errors + 1; end
        btn = 5'b00010; @(negedge clk); btn = 0; repeat (10) @(negedge clk);       // L
        if (ccol != 9 || crow != 6) begin $display("FAIL R-30 L from (14,6) -> (9,6), got (%0d,%0d)", ccol, crow); errors = errors + 1; end
        btn = 5'b01000; @(negedge clk); btn = 0; repeat (10) @(negedge clk);       // U: tie (6,3)/(12,3) -> lower index
        if (ccol != 6 || crow != 3 || idx != 0) begin $display("FAIL R-30 U tie should pick item 0, got (%0d,%0d)", ccol, crow); errors = errors + 1; end
        btn = 5'b01000; @(negedge clk); btn = 0; repeat (10) @(negedge clk);       // U: nothing above
        if (ccol != 6 || crow != 3) begin $display("FAIL R-30 nothing above: cursor must stay"); errors = errors + 1; end

        // R-31 BTNC toggles P0; live side follows
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk);
        if (pts != 16'h0001 || clive != `D_S) begin $display("FAIL R-31 BTNC: pts %h live %0d", pts, clive); errors = errors + 1; end
        // a train on (6,3) locks it
        act = 6'b000100; tx[29:20] = 10'd208; ty[26:18] = 9'd176;
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk);
        if (pts != 16'h0001) begin $display("FAIL R-31 point switched under a train"); errors = errors + 1; end
        act = 0;
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk);
        if (pts != 16'h0000) begin $display("FAIL R-31 point back to straight"); errors = errors + 1; end

        // R-32 entry: (6,3) -D-> (9,6) -D-> (0,9), BTNC releases entry 1
        btn = 5'b00100; @(negedge clk); btn = 0; repeat (10) @(negedge clk);
        btn = 5'b00100; @(negedge clk); btn = 0; repeat (10) @(negedge clk);
        if (ccol != 0 || crow != 9 || cpt) begin $display("FAIL R-30 should reach the entry (0,9), got (%0d,%0d)", ccol, crow); errors = errors + 1; end
        btn = 5'b10000; @(negedge clk); btn = 0; @(negedge clk); @(negedge clk);
        if (gates != 1 || pts != 0) begin $display("FAIL R-32 gate pulses %0d", gates); errors = errors + 1; end

        // new level: back to item 0, points straight
        btn = 5'b00001; @(negedge clk); btn = 0; repeat (10) @(negedge clk);
        load = 1; @(negedge clk); load = 0; repeat (3) @(negedge clk);
        if (idx != 0 || ccol != 6 || crow != 3 || pts != 0) begin $display("FAIL new level should reset cursor and points"); errors = errors + 1; end

        if (errors == 0) $display("PASS tb_control_unit");
        $finish;
    end
endmodule

// ============================================================================
// railflow_pkg.vh  --  RailFlow shared constants (T-01)
// Owner : Purapong      Spec: RailFlow - Spec: Design (Interface, tile model)
// Every module does `include "railflow_pkg.vh"`. Never retype these numbers.
// ============================================================================
`ifndef RAILFLOW_PKG_VH
`define RAILFLOW_PKG_VH

// ---- sizes -----------------------------------------------------------------
`define MAX_TRAINS   6          // N train slots
`define TILE         32         // tile size in pixels
`define HUD_H        64         // HUD bar height in pixels
`define MAP_COLS     20
`define MAP_ROWS     13
`define CRASH_DIST   32         // |dx| < 32 and |dy| < 32 = crash
`define MAX_POINTS   16
`define MAX_CTL      16
`define NUM_LEVELS   7

// packed train array widths (N = 6)
`define TRN_X_W      (`MAX_TRAINS*10)   // 60
`define TRN_Y_W      (`MAX_TRAINS*9)    // 54
`define TRN_DIR_W    (`MAX_TRAINS*2)    // 12
`define TRN_COL_W    (`MAX_TRAINS*3)    // 18  (dst / stn colour ids)

// ---- game states (game_fsm.state) -----------------------------------------
`define ST_MENU      3'd0
`define ST_PLAY      3'd1
`define ST_PAUSE     3'd2
`define ST_COUNT     3'd3       // COUNTDOWN 3-2-1
`define ST_END       3'd4
`define ST_RULES     3'd5       // how-to-play screen before level 1

// ---- button bit positions in btn_p[4:0] -----------------------------------
`define B_C          4
`define B_U          3
`define B_D          2
`define B_L          1
`define B_R          0

// ---- directions -----------------------------------------------------------
`define D_N          2'd0       // y-
`define D_E          2'd1       // x+
`define D_S          2'd2       // y+
`define D_W          2'd3       // x-

// ---- tile word: [11:8] type  [7:6] dir  [5] turn  [4] spare  [3:0] id -----
`define T_EMPTY      4'd0
`define T_H          4'd1
`define T_V          4'd2
`define T_NE         4'd3
`define T_NW         4'd4
`define T_SE         4'd5
`define T_SW         4'd6
`define T_CROSS      4'd7
`define T_POINT      4'd8
`define T_ENTRY      4'd9
`define T_STATION    4'd10
// tile word field helpers (use on a 12-bit tile word)
`define TILE_TYPE(t) ((t) >> 8)
`define TILE_DIR(t)  (t[7:6])
`define TILE_TURN(t) (t[5])
`define TILE_ID(t)   (t[3:0])

// ---- palette, 12-bit RGB 4:4:4 (V1 Pixel look) ----------------------------
`define C_HUD_BG     12'h124
`define C_OUTLINE    12'h001
`define C_LABEL      12'h89C
`define C_YELLOW     12'hFD3
`define C_RED_BTN    12'hF56
`define C_WHITE      12'hFFF
`define C_GRASS_A    12'h5A4
`define C_GRASS_B    12'h6B5
`define C_RIVER      12'h26D
`define C_WAVE       12'h7BF
`define C_SAND       12'hEDA
`define C_RAIL       12'hCCD
`define C_SLEEPER    12'h642
`define C_RAIL_ON    12'hFFA
`define C_SLP_DIM    12'h473     // sleepers of the branch a point is not set to
`define C_LAMP_STR   12'h3D8
`define C_LAMP_TURN  12'hF92
`define C_TUNNEL     12'h333
`define C_STN_BODY   12'hFED
`define C_NEXT_BOX   12'h235
// station colours, id 0..5
`define C_STN0       12'hF44
`define C_STN1       12'h3AF
`define C_STN2       12'hFD3
`define C_STN3       12'h3D8
`define C_STN4       12'hE4E
`define C_STN5       12'h2DD

`endif

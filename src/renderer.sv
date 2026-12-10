`timescale 1ns / 1ps

module pong_renderer (
    input logic                        video_on,
    input logic                  [9:0] pixel_x,
    input logic                  [9:0] pixel_y,
    input pong_pkg::game_state_t       state,
    input logic                        mode_ai,
    input logic                  [9:0] paddle_x,
    input logic                  [9:0] ai_paddle_x,
    input logic                  [9:0] ball_x,
    input logic                  [9:0] ball_y,
    input logic                  [1:0] lives,
    input logic                  [1:0] ai_lives,
    input logic                        sw_pause,

    output logic [3:0] vga_red,
    output logic [3:0] vga_green,
    output logic [3:0] vga_blue
);
    import pong_pkg::*;

    logic is_wall, is_paddle, is_ai_paddle, is_ball, is_midline;
    logic is_life1, is_life2, is_life3, is_life_icon;
    logic is_ai_life1, is_ai_life2, is_ai_life3, is_ai_life_icon;
    logic is_pause_icon;
    logic is_end_state;
    logic [11:0] rgb;

    assign is_end_state = (state == STATE_GAME_OVER) || (state == STATE_VICTORY);

    // Side walls always drawn; top wall drawn only in Solo mode
    assign is_wall = (pixel_x < WALL_T) ||
                     (pixel_x >= SCREEN_W - WALL_T) ||
                     (!mode_ai && (pixel_y < WALL_T));

    // Player paddle (bottom)
    assign is_paddle = (pixel_x >= paddle_x) && (pixel_x < paddle_x + PADDLE_W) &&
                       (pixel_y >= PADDLE_Y) && (pixel_y < PADDLE_Y + PADDLE_H);

    // AI paddle (top, VS AI mode only)
    assign is_ai_paddle = mode_ai &&
                          (pixel_x >= ai_paddle_x) && (pixel_x < ai_paddle_x + PADDLE_W) &&
                          (pixel_y >= AI_PADDLE_Y) && (pixel_y < AI_PADDLE_Y + PADDLE_H);

    // Ball
    assign is_ball = (pixel_x >= ball_x) && (pixel_x < ball_x + BALL_SIZE) &&
                     (pixel_y >= ball_y) && (pixel_y < ball_y + BALL_SIZE);

    // Player's 3 life squares at top-left (unchanged, red)
    assign is_life1 = (lives >= 2'd1) && (pixel_x >= 10'd22) && (pixel_x < 10'd30) &&
                      (pixel_y >= 10'd20) && (pixel_y < 10'd28);
    assign is_life2 = (lives >= 2'd2) && (pixel_x >= 10'd36) && (pixel_x < 10'd44) &&
                      (pixel_y >= 10'd20) && (pixel_y < 10'd28);
    assign is_life3 = (lives >= 2'd3) && (pixel_x >= 10'd50) && (pixel_x < 10'd58) &&
                      (pixel_y >= 10'd20) && (pixel_y < 10'd28);
    assign is_life_icon = is_life1 || is_life2 || is_life3;

    // AI's 3 life squares at top-right (VS AI mode only, blue)
    assign is_ai_life1 = mode_ai && (ai_lives >= 2'd1) &&
                         (pixel_x >= 10'd610) && (pixel_x < 10'd618) &&
                         (pixel_y >= 10'd20)  && (pixel_y < 10'd28);
    assign is_ai_life2 = mode_ai && (ai_lives >= 2'd2) &&
                         (pixel_x >= 10'd596) && (pixel_x < 10'd604) &&
                         (pixel_y >= 10'd20)  && (pixel_y < 10'd28);
    assign is_ai_life3 = mode_ai && (ai_lives >= 2'd3) &&
                         (pixel_x >= 10'd582) && (pixel_x < 10'd590) &&
                         (pixel_y >= 10'd20)  && (pixel_y < 10'd28);
    assign is_ai_life_icon = is_ai_life1 || is_ai_life2 || is_ai_life3;

    // Centered Pause symbol "||" at (320, 240) in ALL modes (IDLE and PLAY)
    assign is_pause_icon = sw_pause && !is_end_state &&
                           (pixel_y >= 10'd224) && (pixel_y < 10'd256) &&
                           (((pixel_x >= 10'd308) && (pixel_x < 10'd316)) ||
                            ((pixel_x >= 10'd324) && (pixel_x < 10'd332)));

    // Subtle dashed court midline in VS AI mode
    assign is_midline = mode_ai && !is_end_state &&
                        (pixel_y >= 10'd239) && (pixel_y <= 10'd240) &&
                        (pixel_x >= WALL_T) && (pixel_x < SCREEN_W - WALL_T) &&
                        pixel_x[4];

    // Color priority multiplexer
    always_comb begin
        if (!video_on) begin
            // CRITICAL: Must output 0 during VGA blanking intervals
            rgb = 12'h000;
        end else if (is_wall) begin
            if (state == STATE_GAME_OVER) rgb = 12'hF22;  // Red on Loss
            else if (state == STATE_VICTORY) rgb = 12'h2F6;  // Green on Win
            else rgb = 12'h4CE;  // Cyan normal
        end else if (is_pause_icon) begin
            rgb = 12'hFF0;  // Bright Yellow centered pause icon
        end else if (is_ball && !is_end_state) begin
            rgb = 12'hFE2;  // Bright Yellow/Gold ball
        end else if (is_paddle) begin
            rgb = (state == STATE_GAME_OVER) ? 12'h822 : 12'h2F6;  // Green player paddle
        end else if (is_ai_paddle) begin
            rgb = (state == STATE_VICTORY) ? 12'h148 : 12'h26F;  // Blue AI paddle
        end else if (is_life_icon) begin
            rgb = 12'hF33;  // Red player life bar (top-left)
        end else if (is_ai_life_icon) begin
            rgb = 12'h26F;  // Blue AI life bar (top-right)
        end else if (is_midline) begin
            rgb = 12'h224;  // Subtle midline
        end else begin
            if (state == STATE_GAME_OVER) rgb = 12'h200;  // Dark red tint
            else if (state == STATE_VICTORY) rgb = 12'h020;  // Dark green tint
            else rgb = 12'h001;  // Dark background
        end
    end

    assign vga_red   = rgb[11:8];
    assign vga_green = rgb[7:4];
    assign vga_blue  = rgb[3:0];

endmodule

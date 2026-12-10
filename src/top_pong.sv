`timescale 1ns / 1ps

module top_pong (
    input logic        clk,   // 100 MHz oscillator
    input logic        btnC,  // Reset
    input logic        btnU,  // Launch ball
    input logic        btnL,  // Move paddle left
    input logic        btnR,  // Move paddle right
    input logic [15:0] sw,    // sw[1:0]=paddle, sw[3:2]=ball, sw[4]=pause,
                              // sw[14:13]=AI difficulty, sw[15]=AI mode

    output logic       Hsync,
    output logic       Vsync,
    output logic [3:0] vgaRed,
    output logic [3:0] vgaGreen,
    output logic [3:0] vgaBlue,

    output logic [6:0] seg,
    output logic       dp,
    output logic [3:0] an,
    output logic [2:0] led   // Player lives indicator
);
    import pong_pkg::*;

    // Debounced button signals
    logic rst_clean, launch_clean, left_clean, right_clean;

    debouncer u_deb_rst (
        .clk(clk),
        .btn_in(btnC),
        .btn_out(rst_clean)
    );
    debouncer u_deb_launch (
        .clk(clk),
        .btn_in(btnU),
        .btn_out(launch_clean)
    );
    debouncer u_deb_left (
        .clk(clk),
        .btn_in(btnL),
        .btn_out(left_clean)
    );
    debouncer u_deb_right (
        .clk(clk),
        .btn_in(btnR),
        .btn_out(right_clean)
    );

    // VGA timing
    logic video_on, frame_tick;
    logic [9:0] pixel_x, pixel_y;

    vga_controller u_vga (
        .clk       (clk),
        .rst       (rst_clean),
        .hsync     (Hsync),
        .vsync     (Vsync),
        .video_on  (video_on),
        .pixel_x   (pixel_x),
        .pixel_y   (pixel_y),
        .frame_tick(frame_tick)
    );

    // Pong Game Engine
    game_state_t state;
    logic [9:0] paddle_x, ai_paddle_x, ball_x, ball_y;
    logic [1:0] lives, ai_lives;
    logic [15:0] score_bcd;

    pong_game u_game (
        .clk           (clk),
        .rst           (rst_clean),
        .frame_tick    (frame_tick),
        .btn_left      (left_clean),
        .btn_right     (right_clean),
        .btn_launch    (launch_clean),
        .paddle_spd_sel(sw[1:0]),
        .ball_spd_sel  (sw[3:2]),
        .sw_pause      (sw[4]),
        .mode_ai       (sw[15]),
        .ai_diff_sel   (sw[14:13]),
        .state         (state),
        .paddle_x      (paddle_x),
        .ai_paddle_x   (ai_paddle_x),
        .ball_x        (ball_x),
        .ball_y        (ball_y),
        .lives         (lives),
        .ai_lives      (ai_lives),
        .score_bcd     (score_bcd)
    );

    // VGA Pixel Renderer
    pong_renderer u_render (
        .video_on   (video_on),
        .pixel_x    (pixel_x),
        .pixel_y    (pixel_y),
        .state      (state),
        .mode_ai    (sw[15]),
        .paddle_x   (paddle_x),
        .ai_paddle_x(ai_paddle_x),
        .ball_x     (ball_x),
        .ball_y     (ball_y),
        .lives      (lives),
        .ai_lives   (ai_lives),
        .sw_pause   (sw[4]),
        .vga_red    (vgaRed),
        .vga_green  (vgaGreen),
        .vga_blue   (vgaBlue)
    );

    // 7-Segment Score Display
    seven_seg_controller u_7seg (
        .clk   (clk),
        .rst   (rst_clean),
        .bcd_in(score_bcd),
        .seg   (seg),
        .dp    (dp),
        .an    (an)
    );

    // Display remaining player lives on led[2:0]
    always_comb begin
        case (lives)
            2'd3:    led = 3'b111;
            2'd2:    led = 3'b011;
            2'd1:    led = 3'b001;
            default: led = 3'b000;
        endcase
    end

endmodule

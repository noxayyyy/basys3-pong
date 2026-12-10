`timescale 1ns / 1ps

module vga_controller (
    input  logic       clk,        // 100 MHz system clock
    input  logic       rst,
    output logic       hsync,      // Active-low horizontal sync
    output logic       vsync,      // Active-low vertical sync
    output logic       video_on,   // High inside 640x480 active display
    output logic [9:0] pixel_x,    // 0..799
    output logic [9:0] pixel_y,    // 0..524
    output logic       frame_tick  // Single 100MHz pulse once per frame (60 Hz)
);
    // 640x480 @ 60Hz timing constants
    localparam int H_ACTIVE = 640;
    localparam int H_FP     = 16;
    localparam int H_SYNC   = 96;
    localparam int H_BP     = 48;
    localparam int H_TOTAL  = H_ACTIVE + H_FP + H_SYNC + H_BP;  // 800

    localparam int V_ACTIVE = 480;
    localparam int V_FP     = 10;
    localparam int V_SYNC   = 2;
    localparam int V_BP     = 33;
    localparam int V_TOTAL  = V_ACTIVE + V_FP + V_SYNC + V_BP;  // 525

    // Generate 25 MHz clock enable (100 MHz / 4)
    logic [1:0] clk_div;
    logic       pixel_tick;

    always_ff @(posedge clk) begin
        if (rst) clk_div <= 2'd0;
        else clk_div <= clk_div + 2'd1;
    end

    assign pixel_tick = (clk_div == 2'd0);

    // Horizontal and Vertical pixel counters
    always_ff @(posedge clk) begin
        if (rst) begin
            pixel_x <= 10'd0;
            pixel_y <= 10'd0;
        end else if (pixel_tick) begin
            if (pixel_x == H_TOTAL - 1) begin
                pixel_x <= 10'd0;
                if (pixel_y == V_TOTAL - 1) pixel_y <= 10'd0;
                else pixel_y <= pixel_y + 10'd1;
            end else begin
                pixel_x <= pixel_x + 10'd1;
            end
        end
    end

    // Registered sync signals (active-low)
    always_ff @(posedge clk) begin
        if (rst) begin
            hsync <= 1'b1;
            vsync <= 1'b1;
        end else begin
            hsync <= ~((pixel_x >= (H_ACTIVE + H_FP)) && (pixel_x < (H_ACTIVE + H_FP + H_SYNC)));
            vsync <= ~((pixel_y >= (V_ACTIVE + V_FP)) && (pixel_y < (V_ACTIVE + V_FP + V_SYNC)));
        end
    end

    assign video_on   = (pixel_x < H_ACTIVE) && (pixel_y < V_ACTIVE);
    assign frame_tick = pixel_tick && (pixel_x == 10'd0) && (pixel_y == V_ACTIVE);

endmodule

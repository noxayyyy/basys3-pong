`timescale 1ns / 1ps

module seven_seg_controller (
    input  logic        clk,     // 100 MHz
    input  logic        rst,
    input  logic [15:0] bcd_in,  // {d3, d2, d1, d0}
    output logic [ 6:0] seg,     // Active-low {g,f,e,d,c,b,a}
    output logic        dp,      // Active-low decimal point
    output logic [ 3:0] an       // Active-low digit anodes
);
    logic [17:0] refresh_cnt;
    logic [ 1:0] digit_sel;
    logic [ 3:0] current_digit;

    always_ff @(posedge clk) begin
        if (rst) refresh_cnt <= 18'd0;
        else refresh_cnt <= refresh_cnt + 18'd1;
    end

    assign digit_sel = refresh_cnt[17:16];
    assign dp        = 1'b1;  // Decimal point always OFF

    // Anode & digit multiplexing
    always_comb begin
        case (digit_sel)
            2'd0: begin
                an            = 4'b1110;  // Rightmost digit (AN0)
                current_digit = bcd_in[3:0];
            end
            2'd1: begin
                an            = 4'b1101;  // AN1
                current_digit = bcd_in[7:4];
            end
            2'd2: begin
                an            = 4'b1011;  // AN2
                current_digit = bcd_in[11:8];
            end
            2'd3: begin
                an            = 4'b0111;  // Leftmost digit (AN3)
                current_digit = bcd_in[15:12];
            end
        endcase
    end

    // BCD to Active-Low 7-Segment Decoder: seg = {g, f, e, d, c, b, a}
    always_comb begin
        case (current_digit)
            4'd0:    seg = 7'b100_0000;
            4'd1:    seg = 7'b111_1001;
            4'd2:    seg = 7'b010_0100;
            4'd3:    seg = 7'b011_0000;
            4'd4:    seg = 7'b001_1001;
            4'd5:    seg = 7'b001_0010;
            4'd6:    seg = 7'b000_0010;
            4'd7:    seg = 7'b111_1000;
            4'd8:    seg = 7'b000_0000;
            4'd9:    seg = 7'b001_0000;
            default: seg = 7'b111_1111; // Blank
        endcase
    end

endmodule

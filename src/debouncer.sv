`timescale 1ns / 1ps

module debouncer #(
    parameter int COUNT_MAX = 1_000_000  // 10 ms at 100 MHz
) (
    input  logic clk,
    input  logic btn_in,
    output logic btn_out
);
    logic sync_0 = 1'b0;
    logic sync_1 = 1'b0;
    logic btn_reg = 1'b0;
    logic [$clog2(COUNT_MAX)-1:0] count = '0;

    // 2-stage flip-flop synchronizer to prevent metastability
    always_ff @(posedge clk) begin
        sync_0 <= btn_in;
        sync_1 <= sync_0;
    end

    // Debounce counter
    always_ff @(posedge clk) begin
        if (sync_1 == btn_reg) begin
            count <= '0;
        end else begin
            if (count == COUNT_MAX - 1) begin
                btn_reg <= sync_1;
                count   <= '0;
            end else begin
                count <= count + 1'b1;
            end
        end
    end

    assign btn_out = btn_reg;
endmodule

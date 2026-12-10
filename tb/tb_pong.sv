`timescale 1ns / 1ps

module tb_pong;
    logic        clk = 0;
    logic        btnC = 0, btnU = 0, btnL = 0, btnR = 0;
    logic [15:0] sw = 16'h0005; // Solo mode, Normal ball (01), Normal paddle (01)

    logic       Hsync, Vsync;
    logic [3:0] vgaRed, vgaGreen, vgaBlue;
    logic [6:0] seg;
    logic       dp;
    logic [3:0] an;
    logic [2:0] led;

    // 100 MHz clock
    always #5 clk = ~clk;

    top_pong dut (.*);

    // Override debouncer count in simulation
    defparam dut.u_deb_rst.COUNT_MAX    = 10;
    defparam dut.u_deb_launch.COUNT_MAX = 10;
    defparam dut.u_deb_left.COUNT_MAX   = 10;
    defparam dut.u_deb_right.COUNT_MAX  = 10;

    initial begin
        // Reset
        btnC = 1;
        #500;
        btnC = 0;
        #500;

        // 1. Test Solo mode launch
        btnU = 1;
        btnR = 1;
        #18_000_000;
        btnU = 0;
        btnR = 0;

        // 2. Switch to VS AI mode (sw[15]=1), Hard AI (sw[14:13]=10), Fast ball/paddle
        sw = 16'b1_10_00000000_0_10_10;
        #500;
        btnU = 1; // Launch in AI mode
        #36_000_000;
        btnU = 0;

        // 3. Test centered pause icon while playing
        sw[4] = 1'b1;
        #18_000_000;

        $finish;
    end
endmodule

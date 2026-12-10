`timescale 1ns / 1ps

package pong_pkg;
    typedef enum logic [1:0] {
        STATE_IDLE      = 2'd0,
        STATE_PLAY      = 2'd1,
        STATE_GAME_OVER = 2'd2,
        STATE_VICTORY   = 2'd3
    } game_state_t;

    // Shared Geometry Constants
    localparam int SCREEN_W    = 640;
    localparam int SCREEN_H    = 480;
    localparam int WALL_T      = 10;
    localparam int PADDLE_W    = 88;
    localparam int PADDLE_H    = 12;
    localparam int PADDLE_Y    = 450;
    localparam int AI_PADDLE_Y = 40;
    localparam int BALL_SIZE   = 10;
endpackage

module pong_game (
    input logic       clk,
    input logic       rst,             // btnC (debounced)
    input logic       frame_tick,      // 60 Hz update pulse
    input logic       btn_left,
    input logic       btn_right,
    input logic       btn_launch,      // btnU
    input logic [1:0] paddle_spd_sel,  // sw[1:0]: 4 player paddle speeds
    input logic [1:0] ball_spd_sel,    // sw[3:2]: 4 ball speeds
    input logic       sw_pause,        // sw[4]: 1 = pause
    input logic       mode_ai,         // sw[15]: 0 = Solo Wall, 1 = VS AI
    input logic [1:0] ai_diff_sel,     // sw[14:13]: 4 AI difficulties

    output pong_pkg::game_state_t state,
    output logic [9:0] paddle_x,
    output logic [9:0] ai_paddle_x,
    output logic [9:0] ball_x,
    output logic [9:0] ball_y,
    output logic [1:0] lives,
    output logic [1:0] ai_lives,
    output logic [15:0] score_bcd  // 4 BCD digits: {thousands, hundreds, tens, ones}
);
    import pong_pkg::*;

    localparam logic [9:0] PADDLE_X_MIN = WALL_T;
    localparam logic [9:0] PADDLE_X_MAX = SCREEN_W - WALL_T - PADDLE_W;

    logic prev_mode_ai;

    // Signed coordinates prevent unsigned underflow/wraparound bugs
    logic signed [10:0] s_ball_x, s_ball_y;
    logic signed [10:0] s_paddle_x, s_ai_paddle_x;

    // Ball direction & angle flags (allows live speed changes mid-flight)
    logic               ball_dir_x;  // 1 = moving right, 0 = moving left
    logic               ball_dir_y;  // 1 = moving down,  0 = moving up
    logic               ball_outer_angle;  // 1 = steep/outer bounce, 0 = gentle/inner bounce

    // Player & Ball Speed Lookup Values
    logic        [ 4:0] paddle_speed;
    logic signed [ 4:0] ball_vy_mag;
    logic signed [ 4:0] ball_vx_inner;
    logic signed [ 4:0] ball_vx_outer;

    // AI Difficulty Lookup Values
    logic        [ 4:0] ai_speed;
    logic signed [10:0] ai_react_y;
    logic signed [10:0] ai_deadzone;
    logic               ai_recenter;

    // Current frame signed velocities
    logic signed [4:0] cur_vx_mag, cur_vx, cur_vy;

    // Combinational next-step physics signals
    logic signed [10:0] cand_x, cand_y;
    logic next_dir_x, next_dir_y, next_outer;
    logic hit_paddle;
    logic missed_ball;
    logic ai_missed_ball;

    // Combinational AI tracking signals
    logic signed [10:0] ai_center_x, ai_target_x, ai_err, ai_abs_err, ai_step;
    logic [9:0] ai_next_x;

    assign s_paddle_x    = $signed({1'b0, paddle_x});
    assign s_ai_paddle_x = $signed({1'b0, ai_paddle_x});
    assign ball_x        = s_ball_x[9:0];
    assign ball_y        = s_ball_y[9:0];

    // 4-state Player Paddle Speed LUT (sw[1:0])
    always_comb begin
        case (paddle_spd_sel)
            2'b00:   paddle_speed = 5'd3;  // Slow
            2'b01:   paddle_speed = 5'd5;  // Normal
            2'b10:   paddle_speed = 5'd7;  // Fast
            2'b11:   paddle_speed = 5'd10;  // Turbo
            default: paddle_speed = 5'd5;
        endcase
    end

    // 4-state Ball Speed LUT (sw[3:2])
    always_comb begin
        case (ball_spd_sel)
            2'b00: begin  // Slow
                ball_vy_mag   = 5'sd2;
                ball_vx_inner = 5'sd1;
                ball_vx_outer = 5'sd2;
            end
            2'b01: begin  // Normal
                ball_vy_mag   = 5'sd3;
                ball_vx_inner = 5'sd2;
                ball_vx_outer = 5'sd4;
            end
            2'b10: begin  // Fast
                ball_vy_mag   = 5'sd5;
                ball_vx_inner = 5'sd3;
                ball_vx_outer = 5'sd5;
            end
            2'b11: begin  // Turbo
                ball_vy_mag   = 5'sd7;
                ball_vx_inner = 5'sd4;
                ball_vx_outer = 5'sd7;
            end
            default: begin
                ball_vy_mag   = 5'sd3;
                ball_vx_inner = 5'sd2;
                ball_vx_outer = 5'sd4;
            end
        endcase
    end

    // 4-state AI Difficulty LUT (sw[14:13])
    always_comb begin
        case (ai_diff_sel)
            2'b00: begin  // Easy: slow, late reaction, no recenter
                ai_speed    = 5'd3;
                ai_react_y  = 11'sd180;
                ai_deadzone = 11'sd16;
                ai_recenter = 1'b0;
            end
            2'b01: begin  // Medium: moderate speed, mid-court reaction, beatable with angles
                ai_speed    = 5'd4;
                ai_react_y  = 11'sd250;
                ai_deadzone = 11'sd10;
                ai_recenter = 1'b0;
            end
            2'b10: begin  // Hard: fast, wide reaction, beatable by baiting cross-court shots
                ai_speed    = 5'd6;
                ai_react_y  = 11'sd300;
                ai_deadzone = 11'sd5;
                ai_recenter = 1'b0;
            end
            2'b11: begin  // Brutal: turbo speed, full-court tracking + recenter (boss mode)
                ai_speed    = 5'd10;
                ai_react_y  = 11'sd480;
                ai_deadzone = 11'sd3;
                ai_recenter = 1'b1;
            end
            default: begin
                ai_speed    = 5'd4;
                ai_react_y  = 11'sd250;
                ai_deadzone = 11'sd10;
                ai_recenter = 1'b0;
            end
        endcase
    end

    assign cur_vx_mag = ball_outer_angle ? ball_vx_outer : ball_vx_inner;
    assign cur_vx     = ball_dir_x ? cur_vx_mag : -cur_vx_mag;
    assign cur_vy     = ball_dir_y ? ball_vy_mag : -ball_vy_mag;

    // Clamped-step AI paddle tracking (prevents jitter/overshoot)
    always_comb begin
        ai_center_x = s_ai_paddle_x + $signed(PADDLE_W / 2);
        ai_next_x   = ai_paddle_x;

        if (!ball_dir_y && (s_ball_y < ai_react_y)) begin
            ai_target_x = s_ball_x + ($signed(BALL_SIZE) / 2);
        end else if (ai_recenter) begin
            ai_target_x = $signed(SCREEN_W / 2);
        end else begin
            ai_target_x = ai_center_x;
        end

        ai_err = ai_target_x - ai_center_x;

        if (ai_err > ai_deadzone) begin
            ai_step = (ai_err > $signed({1'b0, ai_speed})) ? $signed({1'b0, ai_speed}) : ai_err;
            if (ai_paddle_x + ai_step[9:0] < PADDLE_X_MAX) ai_next_x = ai_paddle_x + ai_step[9:0];
            else ai_next_x = PADDLE_X_MAX;
        end else if (ai_err < -ai_deadzone) begin
            ai_abs_err = -ai_err;
            ai_step = (ai_abs_err > $signed({1'b0, ai_speed})) ? $signed({1'b0, ai_speed}) :
                ai_abs_err;
            if (ai_paddle_x > PADDLE_X_MIN + ai_step[9:0]) ai_next_x = ai_paddle_x - ai_step[9:0];
            else ai_next_x = PADDLE_X_MIN;
        end
    end

    // Combinational ball collision & bounce computation
    always_comb begin
        cand_x         = s_ball_x + cur_vx;
        cand_y         = s_ball_y + cur_vy;
        next_dir_x     = ball_dir_x;
        next_dir_y     = ball_dir_y;
        next_outer     = ball_outer_angle;
        hit_paddle     = 1'b0;
        missed_ball    = 1'b0;
        ai_missed_ball = 1'b0;

        // 1. Left & Right Wall Collisions
        if ((cand_x <= $signed(WALL_T)) && !ball_dir_x) begin
            cand_x     = $signed(WALL_T);
            next_dir_x = 1'b1;
        end else if ((cand_x + $signed(
                BALL_SIZE
            ) >= $signed(
                SCREEN_W - WALL_T
            )) && ball_dir_x) begin
            cand_x     = $signed(SCREEN_W - WALL_T - BALL_SIZE);
            next_dir_x = 1'b0;
        end

        // 2. Top Boundary: Solid Wall (Solo) vs AI Paddle + Goal (VS AI)
        if (!mode_ai) begin
            if ((cand_y <= $signed(WALL_T)) && !ball_dir_y) begin
                cand_y     = $signed(WALL_T);
                next_dir_y = 1'b1;
            end
        end else begin
            if (!ball_dir_y && (cand_y <= $signed(
                    AI_PADDLE_Y + PADDLE_H
                )) && (s_ball_y >= $signed(
                    AI_PADDLE_Y
                )) && (cand_x + $signed(
                    BALL_SIZE
                ) >= s_ai_paddle_x) && (cand_x <= s_ai_paddle_x + $signed(
                    PADDLE_W
                ))) begin

                cand_y     = $signed(AI_PADDLE_Y + PADDLE_H);
                next_dir_y = 1'b1;  // Bounce downward

                if ((cand_x + ($signed(BALL_SIZE) / 2)) < (s_ai_paddle_x + 11'sd22)) begin
                    next_dir_x = 1'b0;
                    next_outer = 1'b1;
                end else if ((cand_x + ($signed(BALL_SIZE) / 2)) < (s_ai_paddle_x + 11'sd44)) begin
                    next_dir_x = 1'b0;
                    next_outer = 1'b0;
                end else if ((cand_x + ($signed(BALL_SIZE) / 2)) < (s_ai_paddle_x + 11'sd66)) begin
                    next_dir_x = 1'b1;
                    next_outer = 1'b0;
                end else begin
                    next_dir_x = 1'b1;
                    next_outer = 1'b1;
                end
            end else if (cand_y + $signed(BALL_SIZE) <= 11'sd0) begin
                ai_missed_ball = 1'b1;
            end
        end

        // 3. Player Paddle Collision (only when ball is moving downward)
        if (ball_dir_y && (cand_y + $signed(
                BALL_SIZE
            ) >= $signed(
                PADDLE_Y
            )) && (s_ball_y + $signed(
                BALL_SIZE
            ) <= $signed(
                PADDLE_Y + PADDLE_H
            )) && (cand_x + $signed(
                BALL_SIZE
            ) >= s_paddle_x) && (cand_x <= s_paddle_x + $signed(
                PADDLE_W
            ))) begin

            hit_paddle = 1'b1;
            cand_y     = $signed(PADDLE_Y - BALL_SIZE);
            next_dir_y = 1'b0;  // Bounce upward

            if ((cand_x + ($signed(BALL_SIZE) / 2)) < (s_paddle_x + 11'sd22)) begin
                next_dir_x = 1'b0;  // Far left
                next_outer = 1'b1;
            end else if ((cand_x + ($signed(BALL_SIZE) / 2)) < (s_paddle_x + 11'sd44)) begin
                next_dir_x = 1'b0;  // Inner left
                next_outer = 1'b0;
            end else if ((cand_x + ($signed(BALL_SIZE) / 2)) < (s_paddle_x + 11'sd66)) begin
                next_dir_x = 1'b1;  // Inner right
                next_outer = 1'b0;
            end else begin
                next_dir_x = 1'b1;  // Far right
                next_outer = 1'b1;
            end
        end else if (cand_y >= $signed(SCREEN_H)) begin
            // 4. Missed bottom boundary
            missed_ball = 1'b1;
        end
    end

    // Sequential State, Paddles, Ball, Lives, and BCD Score Update
    always_ff @(posedge clk) begin
        if (rst || (mode_ai != prev_mode_ai)) begin
            prev_mode_ai     <= mode_ai;
            state            <= STATE_IDLE;
            paddle_x         <= (SCREEN_W - PADDLE_W) / 2;
            ai_paddle_x      <= (SCREEN_W - PADDLE_W) / 2;
            s_ball_x         <= $signed(((SCREEN_W - PADDLE_W) / 2) + ((PADDLE_W - BALL_SIZE) / 2));
            s_ball_y         <= $signed(PADDLE_Y - BALL_SIZE);
            ball_dir_x       <= 1'b1;
            ball_dir_y       <= 1'b0;
            ball_outer_angle <= 1'b0;
            lives            <= 2'd3;
            ai_lives         <= 2'd3;
            score_bcd        <= 16'h0000;
        end else if (frame_tick && !sw_pause) begin

            // Player paddle movement active in IDLE and PLAY
            if ((state == STATE_IDLE) || (state == STATE_PLAY)) begin
                if (btn_left && !btn_right) begin
                    if (paddle_x > PADDLE_X_MIN + paddle_speed) paddle_x <= paddle_x - paddle_speed;
                    else paddle_x <= PADDLE_X_MIN;
                end else if (btn_right && !btn_left) begin
                    if (paddle_x + paddle_speed < PADDLE_X_MAX) paddle_x <= paddle_x + paddle_speed;
                    else paddle_x <= PADDLE_X_MAX;
                end
            end

            // Game FSM
            case (state)
                STATE_IDLE: begin
                    ai_paddle_x <= (SCREEN_W - PADDLE_W) / 2;
                    s_ball_x    <= s_paddle_x + $signed((PADDLE_W - BALL_SIZE) / 2);
                    s_ball_y    <= $signed(PADDLE_Y - BALL_SIZE);

                    if (btn_launch) begin
                        state            <= STATE_PLAY;
                        ball_dir_y       <= 1'b0;  // Launch upward
                        ball_dir_x       <= paddle_x[0];  // Pseudo-random left/right
                        ball_outer_angle <= 1'b0;
                    end
                end

                STATE_PLAY: begin
                    if (mode_ai) ai_paddle_x <= ai_next_x;

                    if (missed_ball) begin
                        if (lives <= 2'd1) begin
                            lives <= 2'd0;
                            state <= STATE_GAME_OVER;
                        end else begin
                            lives    <= lives - 2'd1;
                            state    <= STATE_IDLE;
                            s_ball_x <= s_paddle_x + $signed((PADDLE_W - BALL_SIZE) / 2);
                            s_ball_y <= $signed(PADDLE_Y - BALL_SIZE);
                        end
                    end else if (mode_ai && ai_missed_ball) begin
                        // +10 bonus BCD points for scoring past the AI
                        if (score_bcd[7:4] < 4'd9) begin
                            score_bcd[7:4] <= score_bcd[7:4] + 4'd1;
                        end else begin
                            score_bcd[7:4] <= 4'd0;
                            if (score_bcd[11:8] < 4'd9) begin
                                score_bcd[11:8] <= score_bcd[11:8] + 4'd1;
                            end else begin
                                score_bcd[11:8] <= 4'd0;
                                if (score_bcd[15:12] < 4'd9)
                                    score_bcd[15:12] <= score_bcd[15:12] + 4'd1;
                            end
                        end

                        if (ai_lives <= 2'd1) begin
                            ai_lives <= 2'd0;
                            state    <= STATE_VICTORY;
                        end else begin
                            ai_lives <= ai_lives - 2'd1;
                            state    <= STATE_IDLE;
                            s_ball_x <= s_paddle_x + $signed((PADDLE_W - BALL_SIZE) / 2);
                            s_ball_y <= $signed(PADDLE_Y - BALL_SIZE);
                        end
                    end else begin
                        s_ball_x         <= cand_x;
                        s_ball_y         <= cand_y;
                        ball_dir_x       <= next_dir_x;
                        ball_dir_y       <= next_dir_y;
                        ball_outer_angle <= next_outer;

                        // +1 BCD point on player paddle hit
                        if (hit_paddle) begin
                            if (score_bcd[3:0] < 4'd9) begin
                                score_bcd[3:0] <= score_bcd[3:0] + 4'd1;
                            end else begin
                                score_bcd[3:0] <= 4'd0;
                                if (score_bcd[7:4] < 4'd9) begin
                                    score_bcd[7:4] <= score_bcd[7:4] + 4'd1;
                                end else begin
                                    score_bcd[7:4] <= 4'd0;
                                    if (score_bcd[11:8] < 4'd9) begin
                                        score_bcd[11:8] <= score_bcd[11:8] + 4'd1;
                                    end else begin
                                        score_bcd[11:8] <= 4'd0;
                                        if (score_bcd[15:12] < 4'd9)
                                            score_bcd[15:12] <= score_bcd[15:12] + 4'd1;
                                    end
                                end
                            end
                        end
                    end
                end

                STATE_GAME_OVER, STATE_VICTORY: begin
                    // Wait for btnC (rst) or mode switch to restart
                    state <= state;
                end

                default: state <= STATE_IDLE;
            endcase
        end
    end

endmodule

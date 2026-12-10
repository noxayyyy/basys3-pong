# Basys 3 Vertical Pong (Solo & VS AI) — SystemVerilog

A hardware-implemented **1-Player Vertical Pong** arcade game written in **SystemVerilog** for the **Digilent Basys 3 FPGA** (`XC7A35T-1CPG236C`), developed using **Xilinx Vivado Design Suite** for a Digital System Design (DSD) project.

It features two playable modes (**Solo Wall Pong** and **VS AI Opponent**), 4 independent speed levers for both the player paddle and ball, 4 AI difficulty tiers (from *Easy* up to an intentionally impossible *Brutal* survival mode), `640×480 @ 60 Hz` VGA output, debounced button inputs, and a 4-digit 7-segment BCD score display.

---

## Features

- **Two Game Modes (`sw[15]`):**
  - **Solo Wall Mode (`0`):** Bounce the ball off the top, left, and right walls with 3 lives.
  - **VS AI Mode (`1`):** Open top goal defended by an AI-controlled paddle with 3 blue lives. First to lose all 3 lives loses (`Victory` = green court, `Game Over` = red court).
- **4-Level Independent Speed Controls:**
  - **4 Player Paddle Speeds (`sw[1:0]`):** Slow, Normal, Fast, and Turbo.
  - **4 Ball Speeds (`sw[3:2]`):** Slow, Normal, Fast, and Turbo (updates live mid-flight while preserving direction and angle).
- **4-Tier AI Difficulty (`sw[14:13]`):**
  - **Easy / Medium / Hard:** Calibrated to be progressively tougher yet genuinely beatable using sharp cross-court angles.
  - **Brutal (`2'b11`):** Mathematically unbeatable survival/boss mode (`10 px/frame` tracking + auto-recentering).
- **4-Zone Dynamic Paddle Physics:** Hitting the outer edges of a paddle produces steeper horizontal return angles than hitting the inner zones.
- **Pause Anywhere (`sw[4]`):** Freezes physics and displays a centered yellow `||` icon in both `IDLE` and `PLAY` states.
- **Score & Lives HUD:**
  - **4-Digit 7-Segment Display:** Live decimal score (`0000`–`9999`), awarding `+1` per paddle return and `+10` bonus points when scoring past the AI.
  - **On-Screen & LED Lives:** Player's 3 red life blocks (top-left, mirrored on `led[2:0]`) and AI's 3 blue life blocks (top-right in VS AI mode).

---

## Hardware & Software Requirements

- **FPGA Board:** Digilent Basys 3 — Xilinx Artix-7 (`XC7A35T-1CPG236C` / Vivado Part: `xc7a35tcpg236-1`)
- **EDA Tool:** Xilinx Vivado Design Suite (SystemVerilog)
- **Display:** VGA Monitor (`640×480 @ 60 Hz`, 12-bit RGB)
- **Cable:** Micro-USB cable (for JTAG programming & power) + VGA cable

---

## Controls & Hardware Mapping

### Pushbuttons
| Button | Pin | Action |
| :--- | :---: | :--- |
| **`btnL`** | `W19` | Move player paddle Left |
| **`btnR`** | `T17` | Move player paddle Right |
| **`btnU`** | `T18` | Launch (serve) ball from paddle |
| **`btnC`** | `U18` | Reset game (`Score = 0000`, `Lives = 3`) |

### Slide Switches
| Switch(es) | Function | States |
| :--- | :--- | :--- |
| **`sw[1:0]`** | **Player Paddle Speed** | `00`: Slow (`3 px/f`) · `01`: Normal (`5 px/f`) · `10`: Fast (`7 px/f`) · `11`: Turbo (`10 px/f`) |
| **`sw[3:2]`** | **Ball Speed** | `00`: Slow (`vy=2`) · `01`: Normal (`vy=3`) · `10`: Fast (`vy=5`) · `11`: Turbo (`vy=7`) |
| **`sw[4]`** | **Pause** | `0`: Active · `1`: Paused (centered `||` icon) |
| **`sw[14:13]`** | **AI Difficulty** *(VS AI Mode)* | `00`: Easy · `01`: Medium · `10`: Hard · `11`: Brutal (Impossible) |
| **`sw[15]`** | **Game Mode** | `0`: Solo Wall Pong · `1`: VS AI Opponent *(auto-resets on toggle)* |

### AI Difficulty Tuning
| Level (`sw[14:13]`) | Max Speed | Reaction Window | Deadzone | Auto-Recenter | Beatable? |
| :---: | :---: | :---: | :---: | :---: | :---: |
| **`00` Easy** | `3 px/f` | `y < 180` | `16 px` | No | Yes |
| **`01` Medium** | `4 px/f` | `y < 250` | `10 px` | No | Yes |
| **`10` Hard** | `6 px/f` | `y < 300` | `5 px` | No | Yes (bait cross-court shots) |
| **`11` Brutal** | `10 px/f` | `y < 480` (full court) | `3 px` | Yes | **No (Impossible Survival Mode)** |

### On-Board Indicators
- **`led[2:0]`**: Remaining player lives (`3` LEDs → `0` LEDs)
- **`seg[6:0]`, `an[3:0]`**: 4-digit BCD score (`0000`–`9999`)

---

## System Architecture

```text
                +------------------+
  btnC/U/L/R -->|   debouncer (x4) |----+
                +------------------+    |
                                        v
  100 MHz clk ->+------------------+  +-------------+      +---------------+
                |  vga_controller  |->|  pong_game  |----->| pong_renderer |--> VGA (RGB, Hsync, Vsync)
                | (25MHz tick,60Hz)|  | (FSM+Physics|      +---------------+
                +------------------+  |  + AI + BCD)|
                                      +-------------+
                                             |
                                             +----> seven_seg_controller --> 7-Seg Score
                                             +----> led[2:0]             --> Player Lives
```

### Repository Structure
| File | Description |
| :--- | :--- |
| `top_pong.sv` | Top-level module wiring peripherals, debouncers, VGA, game logic, and 7-segment driver |
| `pong_game.sv` | Contains `pong_pkg`, game FSM (`IDLE`, `PLAY`, `GAME_OVER`, `VICTORY`), collision physics, AI tracker, and BCD score counter |
| `pong_renderer.sv` | Combinational 12-bit RGB pixel generator (walls, paddles, ball, life bars, midline, centered pause symbol) |
| `vga_controller.sv` | Generates `640×480 @ 60 Hz` `hsync`, `vsync`, `video_on`, and `60 Hz` `frame_tick` using a `25 MHz` clock enable |
| `debouncer.sv` | 2-FF metastability synchronizer and ~10 ms mechanical switch debouncer |
| `seven_seg_controller.sv` | Time-multiplexed (~381 Hz) common-anode 7-segment display driver |
| `basys3_pong.xdc` | Master pin and clock constraints for the Basys 3 (`xc7a35tcpg236-1`) |
| `tb_pong.sv` | SystemVerilog simulation testbench verifying reset, VGA sync timing, Solo mode, VS AI mode, and Pause |

---

## Key Hardware Design Decisions

1. **Single `100 MHz` Clock Domain:** Instead of instantiating a secondary `25 MHz` clock, `vga_controller` generates a `pixel_tick` clock enable every 4 cycles (`100 MHz / 4`), eliminating clock-domain crossing (CDC) complexity.
2. **Tear-Free Physics (`frame_tick`):** All ball, paddle, and AI updates execute on a single-cycle `60 Hz` pulse at the start of vertical blanking (`pixel_x == 0, pixel_y == 480`).
3. **Jitter-Free Clamped-Step AI:** The AI paddle caps each movement step to `min(ai_speed, |target_x - ai_center_x|)` inside a deadzone, preventing 1-pixel oscillation when tracking or recentering.
4. **Zero-Division BCD Scoring:** Score increments directly in 4-digit Binary Coded Decimal (`score_bcd[15:0]`), avoiding costly hardware division/modulo LUTs.
5. **Signed Coordinate Math:** Physics calculations use 11-bit signed integers (`logic signed [10:0]`) to prevent unsigned underflow/wraparound at screen boundaries.

---

## How to Build & Run in Vivado

1. **Create a Vivado RTL Project:**
   - Select part **`xc7a35tcpg236-1`** (or the **Basys3** board preset).
2. **Add Sources:**
   - Add all `.sv` design files (`top_pong.sv`, `pong_game.sv`, `pong_renderer.sv`, `vga_controller.sv`, `debouncer.sv`, `seven_seg_controller.sv`) as **Design Sources**.
   - Ensure `top_pong` is set as the top module and file types are set to **SystemVerilog**.
   - Add `basys3_pong.xdc` as a **Constraints** file.
   - *(Optional)* Add `tb_pong.sv` as a **Simulation Source**.
3. **Simulate (Optional):**
   - Run **Behavioral Simulation** and press **Run All (`F3`)** so the simulation runs past `1000 ns` to cover full `16.8 ms` VGA frames.
4. **Generate Bitstream & Program:**
   - Click **Generate Bitstream**.
   - Connect the Basys 3 via micro-USB (`PROG` port), attach a VGA monitor, ensure jumper `JP1` is set to **JTAG**, and turn the power switch (`SW16`) **ON**.
   - Open **Hardware Manager → Open Target → Auto Connect → Program Device** and flash `top_pong.bit`.

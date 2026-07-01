// mp3_ctrl.v - MP3-TF-16P (YX5200) controller via UART
// Single FSM handles frame building and byte-by-byte transmission.
// Uses combinatorial frame_byte[] mux from registered cmd/dh/dl.
//
// Auto-init on power-up:  SELECT TF -> SET VOLUME -> PLAY TRACK 1 -> IDLE
//
// Button events (single-cycle edge pulses) are LATCHED into sticky request
// bits so a press that arrives while a frame is being sent (or during the
// inter-command interval) is remembered and serviced on return to IDLE,
// instead of being silently dropped.  Commands in IDLE:
//   play  -> toggle PLAY(0x0D) / PAUSE(0x0E)   (state tracked in `playing`)
//   next  -> NEXT(0x01)
//   prev  -> PREV(0x02)
//   vol+  -> VOL_UP(0x04)     (module clamps at 30 internally)
//   vol-  -> VOL_DOWN(0x05)   (module clamps at 0  internally)

module mp3_ctrl #(
    parameter CLK_FREQ  = 100_000_000,
    parameter MAX_TRACK = 8      // display track counter wraps here (set to your song count)
) (
    input  wire       clk,
    input  wire       rst_n,

    // Button inputs (single-cycle edge pulses from edge_detect)
    input  wire       btn_play,
    input  wire       btn_next,
    input  wire       btn_prev,
    input  wire       btn_vol_up,
    input  wire       btn_vol_down,

    // UART TX interface
    output reg  [7:0] tx_data,
    output reg        tx_start,
    input  wire       tx_busy,

    // Status LED (ready indicator)
    output reg        led_status,

    // Status outputs for on-board LED display (usable without the module):
    output wire       play_state,   // 1 = playing, 0 = paused
    output wire       tx_active,    // high while a frame is being sent / interval
    output wire [7:0] cur_cmd,      // last command byte issued (YX5200 code)

    // Live values for on-board display
    output wire [4:0] volume_level, // current volume 0..30  (drives the LED bar)
    output wire [7:0] track_num     // current track number  (drives the 7-seg)
);

    // =============================================
    // YX5200 Command Codes
    // =============================================
    localparam [7:0]
        CMD_NEXT     = 8'h01,
        CMD_PREV     = 8'h02,
        CMD_PLAY_TRK = 8'h03,
        CMD_VOL_UP   = 8'h04,
        CMD_VOL_DOWN = 8'h05,
        CMD_SET_VOL  = 8'h06,
        CMD_SET_DEV  = 8'h09,
        CMD_RESET    = 8'h0C,
        CMD_PLAY     = 8'h0D,
        CMD_PAUSE    = 8'h0E;

    localparam [7:0] DEV_TF    = 8'h02;
    localparam [7:0] DEV_UDISK = 8'h01;

    localparam [7:0] INIT_VOL  = 8'd15;   // startup volume (0-30)
    localparam [7:0] FIRST_TRK = 8'd1;    // first track index (1-based)

    // =============================================
    // Main FSM states (5 states)
    // =============================================
    localparam [2:0]
        S_INIT_WAIT = 3'd0,
        S_SEND      = 3'd1,
        S_WAIT_TX   = 3'd2,
        S_INTERVAL  = 3'd3,
        S_IDLE      = 3'd4;

    reg [2:0] state;

    // ---------------------------------------------------------------
    // Registered command parameters
    // ---------------------------------------------------------------
    reg [7:0] cmd;
    reg [7:0] dh;
    reg [7:0] dl;

    // Local best-effort guess of module play state (no RX feedback line):
    //   1 = playing, 0 = paused/stopped.  Used for the play/pause toggle.
    reg       playing;

    // Local mirrors of module state, kept in sync with the commands we send,
    // purely to drive the on-board display (no RX feedback available):
    reg [4:0] volume;   // 0..30, mirrors module volume
    reg [7:0] track;    // 1..MAX_TRACK, current track number

    // ---------------------------------------------------------------
    // Sticky button-request latches (set by edge pulses, cleared when
    // the request is consumed in S_IDLE).
    // ---------------------------------------------------------------
    reg req_play, req_next, req_prev, req_vup, req_vdn;

    // ---------------------------------------------------------------
    // Frame byte index (0..9) and busy edge-detect register
    // ---------------------------------------------------------------
    reg [3:0] byte_idx;
    reg       tx_busy_r;

    // ---------------------------------------------------------------
    // Init timer: ~2 seconds for module power-up / card mount
    // ---------------------------------------------------------------
    localparam INIT_WAIT_MAX = CLK_FREQ * 2;           // 200M cycles @100MHz
    reg [31:0] init_cnt;

    // ---------------------------------------------------------------
    // Inter-command interval timer: ~100 ms.  Gives the module time to
    // react (especially after device select) and de-bounces the frame rate.
    // ---------------------------------------------------------------
    localparam INTERVAL_MAX = CLK_FREQ / 10;           // 10M cycles @100MHz
    reg [31:0] interval_cnt;

    // ---------------------------------------------------------------
    // Init sequence step tracker
    //   0 = need to send SET_DEV (TF)
    //   1 = need to send SET_VOL
    //   2 = need to send PLAY_TRK(1)
    //   3 = done init -> IDLE
    // ---------------------------------------------------------------
    reg [1:0] init_step;

    // =============================================
    // Combinatorial 10-byte command frame builder
    // =============================================
    wire [15:0] chk_sum;
    wire [ 7:0] chk_h, chk_l;

    // Sum of six payload bytes as a 16-bit number
    assign chk_sum = {8'd0, 8'hFF}
                   + {8'd0, 8'h06}
                   + {8'd0, cmd}
                   + 16'd0              // feedback byte = 0x00
                   + {8'd0, dh}
                   + {8'd0, dl};

    // Two's complement: checksum = ~sum + 1  (= 0 - sum)
    wire [15:0] checksum_val;
    assign checksum_val = (~chk_sum) + 16'd1;
    assign chk_h = checksum_val[15:8];
    assign chk_l = checksum_val[ 7:0];

    // Full 10-byte frame, computed combinationally from cmd/dh/dl
    wire [7:0] frame_byte [0:9];

    assign frame_byte[0] = 8'h7E;        // Start
    assign frame_byte[1] = 8'hFF;        // Version
    assign frame_byte[2] = 8'h06;        // Length
    assign frame_byte[3] = cmd;          // Command
    assign frame_byte[4] = 8'h00;        // Feedback (no ACK)
    assign frame_byte[5] = dh;           // DataH
    assign frame_byte[6] = dl;           // DataL
    assign frame_byte[7] = chk_h;        // Checksum high
    assign frame_byte[8] = chk_l;        // Checksum low
    assign frame_byte[9] = 8'hEF;        // End

    // =============================================
    // Status taps for the on-board LED display
    // =============================================
    assign play_state   = playing;
    assign cur_cmd      = cmd;
    assign tx_active    = (state == S_SEND) ||
                          (state == S_WAIT_TX) ||
                          (state == S_INTERVAL);
    assign volume_level = volume;
    assign track_num    = track;

    // =============================================
    // Single sequential FSM
    // =============================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= S_INIT_WAIT;
            init_cnt     <= 32'd0;
            init_step    <= 2'd0;
            cmd          <= 8'd0;
            dh           <= 8'd0;
            dl           <= 8'd0;
            playing      <= 1'b0;
            volume       <= INIT_VOL[4:0];   // 15
            track        <= FIRST_TRK;       // 1
            req_play     <= 1'b0;
            req_next     <= 1'b0;
            req_prev     <= 1'b0;
            req_vup      <= 1'b0;
            req_vdn      <= 1'b0;
            byte_idx     <= 4'd0;
            tx_data      <= 8'd0;
            tx_start     <= 1'b0;
            tx_busy_r    <= 1'b0;
            interval_cnt <= 32'd0;
            led_status   <= 1'b0;
        end else begin
            // Register tx_busy for falling-edge detection
            tx_busy_r <= tx_busy;

            // Latch button events at all times (cleared on consumption below).
            if (btn_play)     req_play <= 1'b1;
            if (btn_next)     req_next <= 1'b1;
            if (btn_prev)     req_prev <= 1'b1;
            if (btn_vol_up)   req_vup  <= 1'b1;
            if (btn_vol_down) req_vdn  <= 1'b1;

            case (state)

                // ---------------------------------------------------
                // INIT_WAIT -- 2-second delay for module power-up
                // ---------------------------------------------------
                S_INIT_WAIT: begin
                    if (init_cnt < INIT_WAIT_MAX) begin
                        init_cnt <= init_cnt + 1'b1;
                    end else begin
                        init_cnt  <= 32'd0;
                        init_step <= 2'd0;
                        // First init command: SELECT TF card
                        cmd <= CMD_SET_DEV;
                        dh  <= 8'd0;
                        dl  <= DEV_TF;
                        byte_idx <= 4'd0;
                        state <= S_SEND;
                    end
                end

                // ---------------------------------------------------
                // SEND -- assert tx_data / tx_start and hold until
                //         uart_tx acknowledges (tx_busy = 1)
                // ---------------------------------------------------
                S_SEND: begin
                    tx_data  <= frame_byte[byte_idx];
                    tx_start <= 1'b1;

                    if (tx_busy)
                        state <= S_WAIT_TX;
                    // else: stay in S_SEND, keep tx_start high
                end

                // ---------------------------------------------------
                // WAIT_TX -- clear tx_start, wait for byte done
                //            detected by tx_busy falling edge
                // ---------------------------------------------------
                S_WAIT_TX: begin
                    tx_start <= 1'b0;

                    if (!tx_busy && tx_busy_r) begin
                        // Byte finished (falling edge on tx_busy)
                        if (byte_idx < 4'd9) begin
                            byte_idx <= byte_idx + 1'b1;
                            state    <= S_SEND;        // next byte
                        end else begin
                            byte_idx     <= 4'd0;
                            interval_cnt <= 32'd0;
                            state        <= S_INTERVAL;
                        end
                    end
                end

                // ---------------------------------------------------
                // INTERVAL -- gap between command frames
                // ---------------------------------------------------
                S_INTERVAL: begin
                    if (interval_cnt < INTERVAL_MAX) begin
                        interval_cnt <= interval_cnt + 1'b1;
                    end else begin
                        interval_cnt <= 32'd0;

                        if (init_step < 2'd2) begin
                            // Send next init command
                            case (init_step)
                                2'd0: begin
                                    cmd <= CMD_SET_VOL;
                                    dh  <= 8'd0;
                                    dl  <= INIT_VOL;
                                end
                                2'd1: begin
                                    cmd <= CMD_PLAY_TRK;
                                    dh  <= 8'd0;
                                    dl  <= FIRST_TRK;
                                end
                                default: ;
                            endcase
                            init_step <= init_step + 1'b1;
                            state <= S_SEND;
                        end else if (init_step == 2'd2) begin
                            // Last init frame (PLAY_TRK) sent: module is
                            // now playing -> go ready.
                            playing    <= 1'b1;
                            led_status <= 1'b1;
                            init_step  <= 2'd3;
                            state      <= S_IDLE;
                        end else begin
                            // Post-command interval done -> back to IDLE
                            state <= S_IDLE;
                        end
                    end
                end

                // ---------------------------------------------------
                // IDLE -- service any latched button request
                //         (priority: play > next > prev > vol+ > vol-)
                // ---------------------------------------------------
                S_IDLE: begin
                    led_status <= 1'b1;

                    if (req_play) begin
                        req_play <= 1'b0;
                        if (playing) begin
                            cmd     <= CMD_PAUSE;
                            playing <= 1'b0;
                        end else begin
                            cmd     <= CMD_PLAY;
                            playing <= 1'b1;
                        end
                        dh    <= 8'd0;
                        dl    <= 8'd0;
                        state <= S_SEND;
                    end else if (req_next) begin
                        req_next <= 1'b0;
                        cmd      <= CMD_NEXT;
                        dh       <= 8'd0;
                        dl       <= 8'd0;
                        playing  <= 1'b1;
                        // advance display track (wrap at MAX_TRACK)
                        track    <= (track < MAX_TRACK) ? (track + 8'd1) : 8'd1;
                        state    <= S_SEND;
                    end else if (req_prev) begin
                        req_prev <= 1'b0;
                        cmd      <= CMD_PREV;
                        dh       <= 8'd0;
                        dl       <= 8'd0;
                        playing  <= 1'b1;
                        // step back display track (wrap to MAX_TRACK)
                        track    <= (track > 8'd1) ? (track - 8'd1) : MAX_TRACK[7:0];
                        state    <= S_SEND;
                    end else if (req_vup) begin
                        req_vup <= 1'b0;
                        cmd     <= CMD_VOL_UP;   // module clamps at 30
                        dh      <= 8'd0;
                        dl      <= 8'd0;
                        volume  <= (volume < 5'd30) ? (volume + 5'd1) : 5'd30;
                        state   <= S_SEND;
                    end else if (req_vdn) begin
                        req_vdn <= 1'b0;
                        cmd     <= CMD_VOL_DOWN; // module clamps at 0
                        dh      <= 8'd0;
                        dl      <= 8'd0;
                        volume  <= (volume > 5'd0) ? (volume - 5'd1) : 5'd0;
                        state   <= S_SEND;
                    end
                end

                default: begin
                    state <= S_INIT_WAIT;
                end

            endcase
        end
    end

endmodule

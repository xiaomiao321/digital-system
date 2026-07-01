// mp3_top.v - Top-level module for MP3-TF-16P controller
// Instantiates all sub-modules and connects them

module mp3_top #(
    parameter CLK_FREQ  = 100_000_000,
    parameter MAX_TRACK = 8          // set to the number of songs on your TF card
) (
    input  wire clk,
    input  wire rst_n,

    // Control buttons (active-high, default low)
    // rst_n is active-low (pulled high, press = GND)
    input  wire btn_play,
    input  wire btn_next,
    input  wire btn_prev,
    input  wire btn_vol_up,
    input  wire btn_vol_down,

    // UART TX output to MP3 module
    output wire tx,

    // On-board status LEDs (D0..D15)
    //   led[0]     = ready (init done)
    //   led[1]     = playing (1) / paused (0)
    //   led[2]     = TX active (a frame is being sent)
    //   led[7:3]   = volume bar (thermometer, 0..5 LEDs for volume 0..30)
    //   led[15:8]  = last YX5200 command byte issued
    output wire [15:0] led,

    // 4-digit 7-segment display (one EGO1 display group) showing track number
    output wire [7:0]  seg,   // segment lines  LED0_CA..CG, DP
    output wire [3:0]  sel    // digit-select   LED_BIT1..4
);

    // =============================================
    // Baud rate generator
    // =============================================
    wire baud_tick;

    baud_gen #(
        .CLK_FREQ(CLK_FREQ),
        .BAUD(9600)
    ) u_baud_gen (
        .clk      (clk),
        .rst_n    (rst_n),
        .baud_tick(baud_tick)
    );

    // =============================================
    // Button debouncing (5 buttons)
    // =============================================
    wire btn_play_db, btn_next_db, btn_prev_db;
    wire btn_vol_up_db, btn_vol_down_db;

    debounce #(
        .CLK_FREQ(CLK_FREQ),
        .DEBOUNCE_MS(20)
    ) u_deb_play (
        .clk    (clk),
        .rst_n  (rst_n),
        .btn_in (btn_play),
        .btn_out(btn_play_db)
    );

    debounce #(
        .CLK_FREQ(CLK_FREQ),
        .DEBOUNCE_MS(20)
    ) u_deb_next (
        .clk    (clk),
        .rst_n  (rst_n),
        .btn_in (btn_next),
        .btn_out(btn_next_db)
    );

    debounce #(
        .CLK_FREQ(CLK_FREQ),
        .DEBOUNCE_MS(20)
    ) u_deb_prev (
        .clk    (clk),
        .rst_n  (rst_n),
        .btn_in (btn_prev),
        .btn_out(btn_prev_db)
    );

    debounce #(
        .CLK_FREQ(CLK_FREQ),
        .DEBOUNCE_MS(20)
    ) u_deb_vol_up (
        .clk    (clk),
        .rst_n  (rst_n),
        .btn_in (btn_vol_up),
        .btn_out(btn_vol_up_db)
    );

    debounce #(
        .CLK_FREQ(CLK_FREQ),
        .DEBOUNCE_MS(20)
    ) u_deb_vol_down (
        .clk    (clk),
        .rst_n  (rst_n),
        .btn_in (btn_vol_down),
        .btn_out(btn_vol_down_db)
    );

    // =============================================
    // Edge detection (rising edge = button press)
    // =============================================
    wire play_edge, next_edge, prev_edge;
    wire vol_up_edge, vol_down_edge;

    edge_detect u_edge_play (
        .clk     (clk),
        .rst_n   (rst_n),
        .signal  (btn_play_db),
        .pos_edge(play_edge)
    );

    edge_detect u_edge_next (
        .clk     (clk),
        .rst_n   (rst_n),
        .signal  (btn_next_db),
        .pos_edge(next_edge)
    );

    edge_detect u_edge_prev (
        .clk     (clk),
        .rst_n   (rst_n),
        .signal  (btn_prev_db),
        .pos_edge(prev_edge)
    );

    edge_detect u_edge_vol_up (
        .clk     (clk),
        .rst_n   (rst_n),
        .signal  (btn_vol_up_db),
        .pos_edge(vol_up_edge)
    );

    edge_detect u_edge_vol_down (
        .clk     (clk),
        .rst_n   (rst_n),
        .signal  (btn_vol_down_db),
        .pos_edge(vol_down_edge)
    );

    // =============================================
    // UART transmitter
    // =============================================
    wire [7:0] tx_data;
    wire       tx_start;
    wire       tx_busy;

    uart_tx u_uart_tx (
        .clk      (clk),
        .rst_n    (rst_n),
        .baud_tick(baud_tick),
        .tx_data  (tx_data),
        .tx_start (tx_start),
        .tx       (tx),
        .tx_busy  (tx_busy)
    );

    // =============================================
    // MP3 Controller core
    // =============================================
    wire       ready_led;
    wire       play_led;
    wire       busy_led;
    wire [7:0] cmd_led;
    wire [4:0] volume_level;
    wire [7:0] track_num;

    mp3_ctrl #(
        .CLK_FREQ (CLK_FREQ),
        .MAX_TRACK(MAX_TRACK)
    ) u_mp3_ctrl (
        .clk         (clk),
        .rst_n       (rst_n),
        .btn_play    (play_edge),
        .btn_next    (next_edge),
        .btn_prev    (prev_edge),
        .btn_vol_up  (vol_up_edge),
        .btn_vol_down(vol_down_edge),
        .tx_data     (tx_data),
        .tx_start    (tx_start),
        .tx_busy     (tx_busy),
        .led_status  (ready_led),
        .play_state  (play_led),
        .tx_active   (busy_led),
        .cur_cmd     (cmd_led),
        .volume_level(volume_level),
        .track_num   (track_num)
    );

    // Volume bar: thermometer over led[7:3] (D3..D7) for volume 0..30
    wire [4:0] vol_bar;
    assign vol_bar[0] = (volume_level > 5'd0);
    assign vol_bar[1] = (volume_level > 5'd6);
    assign vol_bar[2] = (volume_level > 5'd12);
    assign vol_bar[3] = (volume_level > 5'd18);
    assign vol_bar[4] = (volume_level > 5'd24);

    // Assemble the 16-bit LED bus (see port comment for the layout)
    assign led = {cmd_led, vol_bar, busy_led, play_led, ready_led};

    // =============================================
    // 7-segment display: show current track number
    // =============================================
    seg7 #(
        .CLK_FREQ(CLK_FREQ)
    ) u_seg7 (
        .clk  (clk),
        .rst_n(rst_n),
        .value({6'd0, track_num}),
        .seg  (seg),
        .sel  (sel)
    );

endmodule

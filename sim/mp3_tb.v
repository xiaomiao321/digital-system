// mp3_tb.v - Self-checking testbench for the MP3-TF-16P controller.
//
// Strategy:
//   * Instantiate mp3_top with a SMALL CLK_FREQ so the 2 s power-up wait and
//     the 100 ms interval scale down to a few thousand cycles (fast sim).
//     CLK_FREQ = 96000 with BAUD = 9600 gives exactly 10 clk / UART bit.
//   * A background "UART sniffer" decodes the tx line back into bytes.
//   * The scoreboard checks the auto-init frames and every button-press frame
//     for correct framing (7E..EF), command, payload and YX5200 checksum.
//
`timescale 1ns/1ps

module mp3_tb;

    // ---- timing ----
    localparam integer CLKP     = 10;              // 10 ns clock (100 MHz-like)
    localparam integer SIMFREQ  = 96000;           // scaled CLK_FREQ for the DUT
    localparam integer OVERSAMP = SIMFREQ / 9600;  // = 10 clk per UART bit
    localparam integer BIT_NS   = OVERSAMP * CLKP;  // = 100 ns per UART bit

    // ---- DUT I/O ----
    reg  clk;
    reg  rst_n;
    reg  btn_play, btn_next, btn_prev, btn_vol_up, btn_vol_down;
    wire tx;
    wire [15:0] led;
    wire [7:0]  seg;
    wire [3:0]  sel;

    mp3_top #(.CLK_FREQ(SIMFREQ), .MAX_TRACK(8)) dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .btn_play    (btn_play),
        .btn_next    (btn_next),
        .btn_prev    (btn_prev),
        .btn_vol_up  (btn_vol_up),
        .btn_vol_down(btn_vol_down),
        .tx          (tx),
        .led         (led),
        .seg         (seg),
        .sel         (sel)
    );

    // ---- clock ----
    initial clk = 1'b0;
    always #(CLKP/2) clk = ~clk;

    // ---- captured bytes ----
    reg [7:0] cap [0:255];
    integer   cap_n;
    integer   errors;

    // ================================================================
    // Background UART sniffer: 8N1, LSB first, BIT_NS per bit
    // ================================================================
    initial begin : sniffer
        reg [7:0] b;
        integer   i;
        cap_n = 0;
        forever begin
            @(negedge tx);              // start bit edge
            #(BIT_NS*3/2);              // move to middle of data bit 0
            for (i = 0; i < 8; i = i + 1) begin
                b[i] = tx;              // LSB first
                #(BIT_NS);
            end
            cap[cap_n] = b;             // (now inside the stop bit)
            cap_n = cap_n + 1;
        end
    end

    // ================================================================
    // Helpers
    // ================================================================
    // Press one button: hold high past the 20 ms debounce, release, then
    // wait out the frame + 100 ms interval lockout before returning.
    task press(input integer which);
        begin
            case (which)
                0: btn_play     = 1'b1;
                1: btn_next     = 1'b1;
                2: btn_prev     = 1'b1;
                3: btn_vol_up   = 1'b1;
                4: btn_vol_down = 1'b1;
            endcase
            repeat (3000) @(posedge clk);   // > debounce window (1920 cyc)
            btn_play=0; btn_next=0; btn_prev=0; btn_vol_up=0; btn_vol_down=0;
            repeat (15000) @(posedge clk);  // frame + interval + debounce clear
        end
    endtask

    // Confirm the 7-seg scanner cycles through all four digit-selects
    task check_seg_scanning;
        reg [3:0] seen;
        integer   k;
        begin
            seen = 4'b0000;
            for (k = 0; k < 8; k = k + 1) begin
                case (sel)
                    4'b0001: seen[0] = 1'b1;
                    4'b0010: seen[1] = 1'b1;
                    4'b0100: seen[2] = 1'b1;
                    4'b1000: seen[3] = 1'b1;
                    default: ;
                endcase
                repeat (60) @(posedge clk);
            end
            if (seen !== 4'b1111) begin
                errors = errors + 1;
                $display("  ** 7-seg not scanning all 4 digits, saw sel-set = %b", seen);
            end else
                $display("  7-seg scanning OK (all 4 digit-selects active)");
        end
    endtask

    // Check one 10-byte frame at cap[base..base+9]
    task check_frame(input integer base,
                     input [7:0] cmd,
                     input [7:0] dh,
                     input [7:0] dl,
                     input [127:0] name);
        reg [15:0] sum, chk;
        reg [7:0]  eh, el;
        begin
            sum = 16'h00FF + 16'h0006 + cmd + dh + dl;  // feedback = 0
            chk = (~sum) + 16'd1;
            eh  = chk[15:8];
            el  = chk[7:0];

            check_byte(base+0, 8'h7E, name, "start");
            check_byte(base+1, 8'hFF, name, "version");
            check_byte(base+2, 8'h06, name, "length");
            check_byte(base+3, cmd,   name, "cmd");
            check_byte(base+4, 8'h00, name, "feedback");
            check_byte(base+5, dh,    name, "dataH");
            check_byte(base+6, dl,    name, "dataL");
            check_byte(base+7, eh,    name, "chkH");
            check_byte(base+8, el,    name, "chkL");
            check_byte(base+9, 8'hEF, name, "end");
            $display("  [frame %0d] %0s : cmd=0x%02h dh=0x%02h dl=0x%02h chk=%02h%02h  OK-if-no-errors-above",
                     base/10, name, cmd, dh, dl, eh, el);
        end
    endtask

    task check_byte(input integer idx, input [7:0] exp,
                    input [127:0] name, input [63:0] field);
        begin
            if (idx >= cap_n) begin
                $display("  ** MISSING byte %0d (%0s.%0s): only %0d bytes captured",
                         idx, name, field, cap_n);
                errors = errors + 1;
            end else if (cap[idx] !== exp) begin
                $display("  ** MISMATCH byte %0d (%0s.%0s): got 0x%02h expected 0x%02h",
                         idx, name, field, cap[idx], exp);
                errors = errors + 1;
            end
        end
    endtask

    // ================================================================
    // Stimulus
    // ================================================================
    initial begin
        errors  = 0;
        rst_n   = 1'b0;
        btn_play=0; btn_next=0; btn_prev=0; btn_vol_up=0; btn_vol_down=0;

        repeat (50) @(posedge clk);
        rst_n = 1'b1;

        // ---- wait for the auto-init sequence to finish (led[0] = ready) ----
        wait (led[0] == 1'b1);
        repeat (200) @(posedge clk);    // settle
        $display("  init done, led[0]=ready, playing(led[1])=%b, cmd(led[15:8])=0x%02h",
                 led[1], led[15:8]);
        if (cap_n != 30)
            $display("  ** expected 30 init bytes, got %0d", cap_n);
        if (led[1] !== 1'b1)   begin errors=errors+1; $display("  ** led[1] should be 1 (playing) after init"); end
        if (led[15:8] !== 8'h03) begin errors=errors+1; $display("  ** led[15:8] should be 0x03 (PLAY_TRK) after init"); end

        // ---- exercise buttons (playing=1 after init, so play->PAUSE first) ----
        press(0);   // play -> PAUSE
        if (led[1] !== 1'b0) begin errors=errors+1; $display("  ** after 1st play tap, led[1] should be 0 (paused)"); end
        press(0);   // play -> PLAY
        if (led[1] !== 1'b1) begin errors=errors+1; $display("  ** after 2nd play tap, led[1] should be 1 (playing)"); end
        press(1);   // next  -> track 1->2
        if (dut.u_mp3_ctrl.track !== 8'd2) begin errors=errors+1; $display("  ** track should be 2 after next, got %0d", dut.u_mp3_ctrl.track); end
        press(2);   // prev  -> track 2->1
        if (dut.u_mp3_ctrl.track !== 8'd1) begin errors=errors+1; $display("  ** track should be 1 after prev, got %0d", dut.u_mp3_ctrl.track); end
        press(3);   // vol + -> 15->16
        if (dut.u_mp3_ctrl.volume !== 5'd16) begin errors=errors+1; $display("  ** volume should be 16 after vol+, got %0d", dut.u_mp3_ctrl.volume); end
        press(4);   // vol - -> 16->15
        if (dut.u_mp3_ctrl.volume !== 5'd15) begin errors=errors+1; $display("  ** volume should be 15 after vol-, got %0d", dut.u_mp3_ctrl.volume); end

        repeat (2000) @(posedge clk);
        $display("  end state: playing(led[1])=%b  cmd(led[15:8])=0x%02h  vol=%0d  track=%0d",
                 led[1], led[15:8], dut.u_mp3_ctrl.volume, dut.u_mp3_ctrl.track);
        if (led[15:8] !== 8'h05) begin errors=errors+1; $display("  ** led[15:8] should be 0x05 (VOL_DOWN) at end"); end
        // volume bar over led[7:3]: volume 15 -> D3,D4,D5 on -> 5'b00111
        if (led[7:3] !== 5'b00111) begin errors=errors+1; $display("  ** volume bar led[7:3] should be 00111 at vol 15, got %b", led[7:3]); end

        // track wrap-around: prev at track 1 should wrap to MAX_TRACK (8)
        press(2);
        if (dut.u_mp3_ctrl.track !== 8'd8) begin errors=errors+1; $display("  ** track wrap: prev at 1 should give 8, got %0d", dut.u_mp3_ctrl.track); end
        // and the 7-seg scanner should be cycling digits (sel not stuck)
        check_seg_scanning;

        // ---- scoreboard ----
        $display("\n==== Captured %0d bytes (%0d frames) ====", cap_n, cap_n/10);
        check_frame( 0, 8'h09, 8'h00, 8'h02, "SET_DEV(TF)");
        check_frame(10, 8'h06, 8'h00, 8'h0F, "SET_VOL(15)");
        check_frame(20, 8'h03, 8'h00, 8'h01, "PLAY_TRK(1)");
        check_frame(30, 8'h0E, 8'h00, 8'h00, "PAUSE");
        check_frame(40, 8'h0D, 8'h00, 8'h00, "PLAY");
        check_frame(50, 8'h01, 8'h00, 8'h00, "NEXT");
        check_frame(60, 8'h02, 8'h00, 8'h00, "PREV");
        check_frame(70, 8'h04, 8'h00, 8'h00, "VOL_UP");
        check_frame(80, 8'h05, 8'h00, 8'h00, "VOL_DOWN");

        $display("\n==================================================");
        if (errors == 0)
            $display("  TEST PASSED - all frames byte-exact & checksummed");
        else
            $display("  TEST FAILED - %0d error(s)", errors);
        $display("==================================================\n");
        $finish;
    end

    // ---- watchdog ----
    initial begin
        #50_000_000;    // 50 ms sim time
        $display("  ** TIMEOUT - design did not complete in time (cap_n=%0d)", cap_n);
        $finish;
    end

endmodule

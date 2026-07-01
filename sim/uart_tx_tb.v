// uart_tx_tb.v - Verifies the REAL transmit path (baud_gen + uart_tx) at the
// real 100 MHz clock: sends a full YX5200 frame, decodes it back, and MEASURES
// the actual bit period in nanoseconds to confirm the 9600 baud timing.
//
// (The main mp3_tb runs at a scaled clock to keep the 2 s power-up wait short,
//  so it proves byte/framing/checksum correctness but not real-clock timing.
//  This bench closes that gap.)
//
`timescale 1ns/1ps

module uart_tx_tb;

    localparam real CLKP = 10.0;               // 10 ns -> 100 MHz (the real board clock)

    reg        clk, rst_n;
    reg  [7:0] tx_data;
    reg        tx_start;
    wire       tx, tx_busy, baud_tick;

    baud_gen #(.CLK_FREQ(100_000_000), .BAUD(9600)) u_baud (
        .clk(clk), .rst_n(rst_n), .baud_tick(baud_tick));

    uart_tx u_tx (
        .clk(clk), .rst_n(rst_n), .baud_tick(baud_tick),
        .tx_data(tx_data), .tx_start(tx_start), .tx(tx), .tx_busy(tx_busy));

    initial clk = 1'b0;
    always #(CLKP/2.0) clk = ~clk;

    // ---------------------------------------------------------------
    // Measure the real bit period: timestamp every tx edge and keep the
    // smallest gap between consecutive edges (= exactly one UART bit).
    // ---------------------------------------------------------------
    real    t_prev, dt, min_dt;
    integer edges;
    initial begin t_prev = 0.0; min_dt = 1.0e12; edges = 0; end
    always @(tx) begin
        if (rst_n) begin
            dt     = $realtime - t_prev;
            t_prev = $realtime;
            edges  = edges + 1;
            if (edges > 1 && dt < min_dt) min_dt = dt;   // ignore first edge
        end
    end

    // ---------------------------------------------------------------
    // Decode the serial line (8N1, LSB first) using the ideal 9600 bit time.
    // ---------------------------------------------------------------
    localparam real BIT_NS = 1.0e9 / 9600.0;   // 104166.7 ns
    reg [7:0] rx [0:31];
    integer   rxn;
    initial begin : decoder
        reg [7:0] b;
        integer   i;
        rxn = 0;
        forever begin
            @(negedge tx);                 // start bit
            #(BIT_NS*1.5);                 // middle of data bit 0
            for (i = 0; i < 8; i = i + 1) begin
                b[i] = tx;
                #(BIT_NS);
            end
            rx[rxn] = b;
            rxn = rxn + 1;
        end
    end

    // Send one byte using the same handshake mp3_ctrl uses.
    task send_byte(input [7:0] d);
        begin
            @(posedge clk);
            tx_data  <= d;
            tx_start <= 1'b1;
            wait (tx_busy);                // uart accepted the byte
            @(posedge clk);
            tx_start <= 1'b0;
            wait (!tx_busy);               // byte finished (stop bit)
            repeat (20000) @(posedge clk); // let stop bit + idle gap pass (~2 bits)
        end
    endtask

    integer   k, errs;
    reg [7:0] frame [0:9];
    initial begin
        errs = 0;
        tx_data = 8'd0; tx_start = 1'b0; rst_n = 1'b0;
        repeat (20) @(posedge clk);
        rst_n = 1'b1;
        repeat (20) @(posedge clk);

        // The real "select TF card" frame (SET_DEV, dev=0x02)
        frame[0]=8'h7E; frame[1]=8'hFF; frame[2]=8'h06; frame[3]=8'h09; frame[4]=8'h00;
        frame[5]=8'h00; frame[6]=8'h02; frame[7]=8'hFE; frame[8]=8'hF0; frame[9]=8'hEF;

        for (k = 0; k < 10; k = k + 1) send_byte(frame[k]);
        repeat (20000) @(posedge clk);

        $display("\n==== real-clock (100 MHz) UART transmit check ====");
        $display("decoded %0d bytes:", rxn);
        for (k = 0; k < rxn; k = k + 1) begin
            if (k < 10 && rx[k] !== frame[k]) begin
                errs = errs + 1;
                $display("  byte %0d = 0x%02h   ** expected 0x%02h **", k, rx[k], frame[k]);
            end else begin
                $display("  byte %0d = 0x%02h   OK", k, rx[k]);
            end
        end

        $display("");
        $display("  idle level        = %b   (UART idle must be high)", tx);
        $display("  measured bit width= %.1f ns   (ideal %.1f ns)", min_dt, BIT_NS);
        $display("  effective baud    = %.1f     (target 9600)", 1.0e9/min_dt);
        $display("  error vs 9600     = %.3f %%", (1.0e9/min_dt - 9600.0)/9600.0*100.0);
        if (min_dt < BIT_NS*0.98 || min_dt > BIT_NS*1.02) begin
            errs = errs + 1;
            $display("  ** bit period outside +/-2%% of 9600 baud");
        end
        if (tx !== 1'b1) begin
            errs = errs + 1;
            $display("  ** tx not idling high");
        end

        $display("\n==================================================");
        if (errs == 0)
            $display("  UART OK - real frame sent byte-exact at ~9600 baud, 8N1, idle-high");
        else
            $display("  UART CHECK FAILED - %0d error(s)", errs);
        $display("==================================================\n");
        $finish;
    end

    initial begin
        #50_000_000;
        $display("  ** TIMEOUT");
        $finish;
    end

endmodule

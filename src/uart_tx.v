// uart_tx.v - UART transmitter (8N1: 8 data bits, no parity, 1 stop bit)

module uart_tx (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       baud_tick,
    input  wire [7:0] tx_data,
    input  wire       tx_start,
    output reg        tx,
    output reg        tx_busy
);

    // State encoding (one-hot style states)
    localparam [3:0]
        IDLE  = 4'd0,
        START = 4'd1,
        BIT0  = 4'd2,
        BIT1  = 4'd3,
        BIT2  = 4'd4,
        BIT3  = 4'd5,
        BIT4  = 4'd6,
        BIT5  = 4'd7,
        BIT6  = 4'd8,
        BIT7  = 4'd9,
        STOP  = 4'd10;

    reg [3:0] state, next_state;
    reg [7:0] data_buf;

    // State register
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
        end else begin
            state <= next_state;
        end
    end

    // Capture tx_data when start is received (only in IDLE)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            data_buf <= 8'd0;
        end else if (tx_start && state == IDLE) begin
            data_buf <= tx_data;
        end
    end

    // Next state + output logic (combinatorial)
    // tx output is driven in EVERY case so it holds correctly
    // between baud_tick pulses
    always @(*) begin
        next_state = state;
        tx_busy    = 1'b0;

        case (state)

            IDLE: begin
                tx = 1'b1;
                if (baud_tick && tx_start)
                    next_state = START;
            end

            START: begin
                tx      = 1'b0;    // hold low for entire bit period
                tx_busy = 1'b1;
                if (baud_tick)
                    next_state = BIT0;
            end

            BIT0: begin
                tx      = data_buf[0];
                tx_busy = 1'b1;
                if (baud_tick)
                    next_state = BIT1;
            end

            BIT1: begin
                tx      = data_buf[1];
                tx_busy = 1'b1;
                if (baud_tick)
                    next_state = BIT2;
            end

            BIT2: begin
                tx      = data_buf[2];
                tx_busy = 1'b1;
                if (baud_tick)
                    next_state = BIT3;
            end

            BIT3: begin
                tx      = data_buf[3];
                tx_busy = 1'b1;
                if (baud_tick)
                    next_state = BIT4;
            end

            BIT4: begin
                tx      = data_buf[4];
                tx_busy = 1'b1;
                if (baud_tick)
                    next_state = BIT5;
            end

            BIT5: begin
                tx      = data_buf[5];
                tx_busy = 1'b1;
                if (baud_tick)
                    next_state = BIT6;
            end

            BIT6: begin
                tx      = data_buf[6];
                tx_busy = 1'b1;
                if (baud_tick)
                    next_state = BIT7;
            end

            BIT7: begin
                tx      = data_buf[7];
                tx_busy = 1'b1;
                if (baud_tick)
                    next_state = STOP;
            end

            STOP: begin
                tx      = 1'b1;    // hold high for entire stop bit
                tx_busy = 1'b0;
                if (baud_tick)
                    next_state = IDLE;
            end

            default: begin
                tx = 1'b1;
            end

        endcase
    end

endmodule

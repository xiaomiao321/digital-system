// debounce.v - Button debouncer with 20ms window

module debounce #(
    parameter CLK_FREQ     = 100_000_000,
    parameter DEBOUNCE_MS  = 20
) (
    input  wire clk,
    input  wire rst_n,
    input  wire btn_in,
    output reg  btn_out
);

    // Counter for debounce window
    localparam CNT_MAX = CLK_FREQ * DEBOUNCE_MS / 1000 - 1;

    reg [31:0] cnt;
    reg        btn_in_r;
    reg        btn_stable;

    // Synchronize the async input
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            btn_in_r <= 1'b0;
            btn_out  <= 1'b0;
        end else begin
            btn_in_r <= btn_in;
            btn_out  <= btn_stable;
        end
    end

    // Debounce: counter accumulates while input DIFFERS from stable output.
    // A change is accepted only when input differs continuously for
    // CNT_MAX cycles. Bounces (rapid alternations) reset the counter
    // before it saturates, so they are filtered out.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt        <= 32'd0;
            btn_stable <= 1'b0;
        end else begin
            if (btn_in_r != btn_stable) begin
                // Input differs from stable: count towards acceptance
                if (cnt < CNT_MAX) begin
                    cnt <= cnt + 1'b1;
                end else begin
                    // Counter saturated (20 ms): accept the new value
                    btn_stable <= btn_in_r;
                    cnt        <= 32'd0;
                end
            end else begin
                // Input matches stable: reset counter
                cnt <= 32'd0;
            end
        end
    end

endmodule

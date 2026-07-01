// baud_gen.v - Baud rate tick generator (parameterized)
// Generates one clock-cycle pulse at the specified baud rate

module baud_gen #(
    parameter CLK_FREQ = 100_000_000,
    parameter BAUD     = 9600
) (
    input  wire clk,
    input  wire rst_n,
    output reg  baud_tick
);

    // Counter value for one baud period
    // For 100MHz / 9600 = 10416.67 ticks -> use integer division
    localparam BAUD_CNT_MAX = CLK_FREQ / BAUD - 1;

    reg [31:0] cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt       <= 32'd0;
            baud_tick <= 1'b0;
        end else begin
            if (cnt == BAUD_CNT_MAX) begin
                cnt       <= 32'd0;
                baud_tick <= 1'b1;
            end else begin
                cnt       <= cnt + 1'b1;
                baud_tick <= 1'b0;
            end
        end
    end

endmodule

// edge_detect.v - Rising edge detector

module edge_detect (
    input  wire clk,
    input  wire rst_n,
    input  wire signal,
    output reg  pos_edge
);

    reg signal_r;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            signal_r <= 1'b0;
            pos_edge <= 1'b0;
        end else begin
            signal_r <= signal;
            // Rising edge: previous=0, current=1
            pos_edge <= signal && !signal_r;
        end
    end

endmodule

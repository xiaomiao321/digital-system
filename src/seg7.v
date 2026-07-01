// seg7.v - 4-digit 7-segment display driver (time-multiplexed)
// Drives ONE of the EGO1's two 4-digit displays (segment bus LED0_C* +
// digit-selects LED_BIT1..4).  Shows `value` (0..9999) in decimal with
// leading-zero blanking.
//
// Segment bit order (seg[6:0] = {g,f,e,d,c,b,a}, a = seg[0]):
//   seg[0]=CA(a) seg[1]=CB(b) seg[2]=CC(c) seg[3]=CD(d)
//   seg[4]=CE(e) seg[5]=CF(f) seg[6]=CG(g) seg[7]=DP
//
// Polarity: EGO1 segments and digit-selects are active-high (1 = on).
// If your display is dark or inverted, flip SEG_ON / SEL_ON below.

module seg7 #(
    parameter CLK_FREQ = 100_000_000
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [13:0] value,   // number to display, 0..9999
    output reg  [7:0]  seg,      // segment lines LED0_CA..CG,DP
    output reg  [3:0]  sel       // digit enables LED_BIT1..4 (sel[0] = leftmost)
);

    localparam SEG_ON = 1'b1;    // 1 = segment lit
    localparam SEL_ON = 1'b1;    // 1 = digit enabled

    // ~0.5 ms per digit -> ~500 Hz full refresh (no visible flicker)
    localparam DWELL = (CLK_FREQ/2000 > 1) ? CLK_FREQ/2000 : 1;

    reg [31:0] cnt;
    reg [1:0]  pos;              // which digit is active (0..3)

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt <= 32'd0;
            pos <= 2'd0;
        end else if (cnt >= DWELL-1) begin
            cnt <= 32'd0;
            pos <= pos + 1'b1;
        end else begin
            cnt <= cnt + 1'b1;
        end
    end

    // Split value into 4 decimal digits
    wire [3:0] d0 =  value         % 10;   // ones
    wire [3:0] d1 = (value / 10)   % 10;   // tens
    wire [3:0] d2 = (value / 100)  % 10;   // hundreds
    wire [3:0] d3 = (value / 1000) % 10;   // thousands

    // Leading-zero blanking (ones digit is never blanked)
    wire b3 = (value < 1000);
    wire b2 = (value < 100);
    wire b1 = (value < 10);

    reg [3:0] digit;
    reg       blank;
    always @(*) begin
        case (pos)
            2'd0: begin digit = d3; blank = b3; end   // leftmost
            2'd1: begin digit = d2; blank = b2; end
            2'd2: begin digit = d1; blank = b1; end
            default: begin digit = d0; blank = 1'b0; end  // rightmost (ones)
        endcase
    end

    // Decimal font, {g,f,e,d,c,b,a}
    reg [6:0] font;
    always @(*) begin
        case (digit)
            4'd0: font = 7'h3F;
            4'd1: font = 7'h06;
            4'd2: font = 7'h5B;
            4'd3: font = 7'h4F;
            4'd4: font = 7'h66;
            4'd5: font = 7'h6D;
            4'd6: font = 7'h7D;
            4'd7: font = 7'h07;
            4'd8: font = 7'h7F;
            4'd9: font = 7'h6F;
            default: font = 7'h00;
        endcase
    end

    // Drive segment + digit-select outputs (with blanking & polarity)
    always @(*) begin
        if (blank)
            seg = SEG_ON ? 8'h00 : 8'hFF;
        else
            seg = SEG_ON ? {1'b0, font} : ~{1'b0, font};

        case (pos)
            2'd0: sel = SEL_ON ? 4'b0001 : 4'b1110;
            2'd1: sel = SEL_ON ? 4'b0010 : 4'b1101;
            2'd2: sel = SEL_ON ? 4'b0100 : 4'b1011;
            default: sel = SEL_ON ? 4'b1000 : 4'b0111;
        endcase
    end

endmodule

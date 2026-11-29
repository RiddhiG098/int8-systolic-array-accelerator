module requant #(
    parameter signed [31:0] M0      = 5911,   // whole-number multiplier (from params.txt)
    parameter               N_SHIFT = 24      // shift amount: we divide by 2^24 (from params.txt)
) (
    input	  wire signed [31:0] acc,            // layer 1 total, signed 32-bit
    output wire        [7:0]  h               // result, 0..127, fits in 8 bits
);

    wire signed [63:0] prod    = acc * M0;                          // multiply in 64 bits so nothing overflows
    wire signed [63:0] rounded = prod + (64'sd1 <<< (N_SHIFT - 1)); // add half (2^23) so we round to nearest
    wire signed [63:0] shifted = rounded >>> N_SHIFT;               // shift right by 24 = divide by 2^24

    assign h = (acc < 0)      ? 8'd0   :    // negative: ReLU gives 0
               (shifted > 127) ? 8'd127 :   // too big: clamp to 127
                                 shifted[7:0]; // otherwise: the low 8 bits are the answer

endmodule

module array2x2 (                         // a 2x2 grid of PEs
    input  wire               clk,        // clock
    input  wire               rst,        // reset
    input  wire signed [7:0]  a0, a1,     // left inputs for row 0 and row 1 (from matrix A)
    input  wire signed [7:0]  b0, b1,     // top inputs for column 0 and column 1 (from matrix B)
    output wire signed [31:0] c00, c01,   // results of row 0 (each PE's running total)
    output wire signed [31:0] c10, c11    // results of row 1
);

    wire signed [7:0] a00_r, a10_r;       // wires carrying "a" to the RIGHT, out of PE00 and PE10
    wire signed [7:0] b00_d, b01_d;       // wires carrying "b" DOWN, out of PE00 and PE01

    // each line below places one PE; ".pin(signal)" connects a PE pin to a signal
    pe pe00 (.clk(clk), .rst(rst), .a_in(a0),    .b_in(b0),    .a_out(a00_r), .b_out(b00_d), .acc(c00)); // top-left
    pe pe01 (.clk(clk), .rst(rst), .a_in(a00_r), .b_in(b1),    .a_out(),      .b_out(b01_d), .acc(c01)); // top-right: a comes from PE00
    pe pe10 (.clk(clk), .rst(rst), .a_in(a1),    .b_in(b00_d), .a_out(a10_r), .b_out(),      .acc(c10)); // bottom-left: b comes from PE00
    pe pe11 (.clk(clk), .rst(rst), .a_in(a10_r), .b_in(b01_d), .a_out(),      .b_out(),      .acc(c11)); // bottom-right: a from PE10, b from PE01

endmodule

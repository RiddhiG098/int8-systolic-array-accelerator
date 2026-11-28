module mac (                          // a hardware block named "mac"
    input  wire               clk,    // clock: everything updates on its rising edge
    input  wire               rst,    // reset: 1 = clear the accumulator
    input  wire signed [7:0]  a,      // first number (weight), signed 8-bit: -128..127
    input  wire signed [7:0]  b,      // second number (pixel), signed 8-bit: -128..127
    output reg  signed [31:0] acc     // running total, signed 32-bit, holds its value between clocks
);

    always @(posedge clk) begin       // run this block on every rising clock edge
        if (rst)                      // if reset is pressed...
            acc <= 32'sd0;            // ...set the total to 0 (32-bit, signed, decimal 0)
        else                          // otherwise...
            acc <= acc + a * b;       // ...add the product a*b to the running total
    end                               // end of the clocked block

endmodule                             // end of the hardware block

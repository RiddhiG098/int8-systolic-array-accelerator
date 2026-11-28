module pe (                           // one processing element
    input  wire               clk,    // clock
    input  wire               rst,    // reset: 1 = clear everything
    input  wire signed [7:0]  a_in,   // number coming from the LEFT neighbour
    input  wire signed [7:0]  b_in,   // number coming from ABOVE
    output reg  signed [7:0]  a_out,  // same number, passed to the RIGHT (1 clock later)
    output reg  signed [7:0]  b_out,  // same number, passed BELOW (1 clock later)
    output reg  signed [31:0] acc     // this PE's running total (its output number)
);

    always @(posedge clk) begin       // every rising clock edge
        if (rst) begin                // reset pressed?
            a_out <= 8'sd0;           // clear the pass-along register for a
            b_out <= 8'sd0;           // clear the pass-along register for b
            acc   <= 32'sd0;          // clear the running total
        end else begin                // normal operation
            a_out <= a_in;            // pass a to the right neighbour
            b_out <= b_in;            // pass b to the lower neighbour
            acc   <= acc + a_in * b_in; // MAC: add the product to the running total
        end
    end

endmodule

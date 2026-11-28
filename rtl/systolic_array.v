module systolic_array #(parameter N = 4) (   // N x N grid; N is a setting, default 4
    input  wire                 clk,         // clock
    input  wire                 rst,         // reset
    input  wire [8*N-1:0]       a_flat,      // N left inputs packed together: row i at [8*i +: 8]
    input  wire [8*N-1:0]       b_flat,      // N top inputs packed together: column j at [8*j +: 8]
    output wire [32*N*N-1:0]    c_flat       // N*N results packed together: C[i][j] at [32*(i*N+j) +: 32]
);

    wire [8*N*(N+1)-1:0] a_bus;              // all the "a" wires: N rows, N+1 slots each (slot j feeds PE column j)
    wire [8*N*(N+1)-1:0] b_bus;              // all the "b" wires: N+1 rows of slots, N columns

    genvar i, j;                             // loop counters that exist only while the hardware is being built

    generate                                 // start of hardware-building loops
        for (i = 0; i < N; i = i + 1) begin : left      // for each row i: connect the chip's left input
            assign a_bus[8*(i*(N+1)) +: 8] = a_flat[8*i +: 8];   // slot 0 of row i = outside input a[i]
        end

        for (j = 0; j < N; j = j + 1) begin : top       // for each column j: connect the chip's top input
            assign b_bus[8*j +: 8] = b_flat[8*j +: 8];           // slot 0 of the b grid, column j = outside input b[j]
        end

        for (i = 0; i < N; i = i + 1) begin : row       // for each row i...
            for (j = 0; j < N; j = j + 1) begin : col   // ...and each column j: place one PE
                pe u (
                    .clk  (clk),
                    .rst  (rst),
                    .a_in (a_bus[8*(i*(N+1) + j)     +: 8]),   // a arrives from the left neighbour (or the outside)
                    .b_in (b_bus[8*(i*N + j)         +: 8]),   // b arrives from above (or the outside)
                    .a_out(a_bus[8*(i*(N+1) + j + 1) +: 8]),   // a leaves to the right neighbour
                    .b_out(b_bus[8*((i+1)*N + j)     +: 8]),   // b leaves to the PE below
                    .acc  (c_flat[32*(i*N + j)       +: 32])   // this PE's result goes to output slot (i,j)
                );
            end
        end
    endgenerate                              // end of hardware-building loops

endmodule

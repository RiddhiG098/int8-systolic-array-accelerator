module tb_layer1;
    localparam N = 4;                        // grid side: 4x4 PEs
    localparam M = 100;                      // number of images (rows of A)
    localparam K = 784;                      // pixels per image (length of each sum)
    localparam P = 64;                       // neurons in layer 1 (columns of B)
    localparam T = K + 2*(N-1);              // clocks per tile: K to stream + 2(N-1) for the skew wave

    reg clk = 0;                             // clock we create
    reg rst = 1;                             // reset, starts pressed
    reg [8*N-1:0]     a_flat = 0;            // packed left inputs: N pixels of 8 bits
    reg [8*N-1:0]     b_flat = 0;            // packed top inputs: N weights of 8 bits
    wire [32*N*N-1:0] c_flat;                // packed results: N*N totals of 32 bits

    reg signed [7:0]  X    [0:M*K-1];        // pixels: 100 images x 784 (from x_q.hex)
    reg signed [7:0]  W    [0:P*K-1];        // weights: 64 neurons x 784 (from w1.hex)
    reg signed [31:0] BIAS [0:P-1];          // 64 biases (from b1.hex)
    reg signed [31:0] EXP  [0:M*P-1];        // expected totals: 100 images x 64 (from acc1.hex)

    integer i, j, k, t, tr, tc;              // loop counters (tr = tile row, tc = tile column)
    integer got, errors, cycles;             // hardware result, error count, clock counter

    systolic_array #(.N(N)) dut (            // place the array, set its size to N
        .clk(clk), .rst(rst), .a_flat(a_flat), .b_flat(b_flat), .c_flat(c_flat));

    always #5 clk = ~clk;                    // clock flips every 5 units

    initial cycles = 0;                      // clock counter starts at 0
    always @(posedge clk) cycles = cycles + 1;   // count every rising edge

    initial begin
        $readmemh("vectors/x_q.hex", X);     // load the pixels from the hex file
        $readmemh("vectors/w1.hex", W);      // load layer 1 weights
        $readmemh("vectors/b1.hex", BIAS);   // load layer 1 biases
        $readmemh("vectors/acc1.hex", EXP);  // load the expected answers from Python
        errors = 0;                          // no errors yet
        $display("running %0d tiles...", (M/N)*(P/N));   // tell the user it started

        for (tr = 0; tr < M/N; tr = tr + 1)           // tile row: 0 to 24
            for (tc = 0; tc < P/N; tc = tc + 1) begin // tile column: 0 to 15

                // STEP 1: clear the array
                @(negedge clk) rst = 1;               // press reset on a falling edge
                a_flat = 0;  b_flat = 0;              // feed zeros while resetting
                @(negedge clk) rst = 0;               // release it; the array is now cleared

                // STEP 2: feed T clocks of skewed data
                for (t = 0; t < T; t = t + 1) begin
                    for (i = 0; i < N; i = i + 1) begin           // each row of the tile (an image)
                        k = t - i;                                // row i starts i clocks late
                        if (k >= 0 && k < K)
                            a_flat[8*i +: 8] = X[(tr*N + i)*K + k];    // pixel k of image (tr*4 + i)
                        else
                            a_flat[8*i +: 8] = 0;                 // nothing yet or nothing left
                    end
                    for (j = 0; j < N; j = j + 1) begin           // each column of the tile (a neuron)
                        k = t - j;                                // column j starts j clocks late
                        if (k >= 0 && k < K)
                            b_flat[8*j +: 8] = W[(tc*N + j)*K + k];    // weight k of neuron (tc*4 + j)
                        else
                            b_flat[8*j +: 8] = 0;
                    end
                    @(negedge clk);                   // a rising edge happens here and captures these inputs
                end

                // STEP 3: add the bias and check each result against Python's answer
                for (i = 0; i < N; i = i + 1)
                    for (j = 0; j < N; j = j + 1) begin
                        got = c_flat[32*(i*N + j) +: 32] + BIAS[tc*N + j];     // hardware total + bias
                        if (got !== EXP[(tr*N + i)*P + tc*N + j]) begin        // compare with Python's answer
                            errors = errors + 1;
                            if (errors <= 10)                                  // print only the first 10 mismatches
                                $display("MISMATCH image %0d neuron %0d: hw=%0d expected=%0d",
                                         tr*N + i, tc*N + j, got, EXP[(tr*N + i)*P + tc*N + j]);
                        end
                    end
            end

        $display("tiles: %0d, clocks per tile: %0d, compute clocks: %0d", (M/N)*(P/N), T, (M/N)*(P/N)*T);
        $display("total clocks used (including resets): %0d", cycles);
        if (errors == 0) $display("PASS: all %0d layer 1 outputs match acc1.hex", M*P);
        else             $display("FAIL: %0d mismatches", errors);
        $finish;                                  // stop the simulation
    end
endmodule

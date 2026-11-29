module tbX_tiling;
    localparam N = 4;                        // grid side: 4x4 PEs
    localparam M = 8;                        // rows of A (like: images)
    localparam K = 20;                       // length of each sum (like: pixels)
    localparam P = 12;                       // columns of B (like: neurons)
    localparam T = K + 2*(N-1);              // clocks needed per tile: K to stream + 2(N-1) for the skew wave

    reg clk = 0;                             // clock we create
    reg rst = 1;                             // reset, starts pressed
    reg [8*N-1:0]     a_flat = 0;            // packed left inputs (N values of 8 bits)
    reg [8*N-1:0]     b_flat = 0;            // packed top inputs (N values of 8 bits)
    wire [32*N*N-1:0] c_flat;                // packed results (N*N values of 32 bits)

    reg signed [7:0] A [0:M*K-1];            // matrix A stored row by row (8*20 = 160 numbers)
    reg signed [7:0] B [0:K*P-1];            // matrix B stored row by row (20*12 = 240 numbers)
    integer C_hw [0:M*P-1];                  // the big result, assembled tile by tile (8*12 = 96 numbers)
    integer i, j, k, t, tr, tc;              // loop counters (tr = tile row, tc = tile column)
    integer exp_val, errors, cycles;         // expected value, error count, clock counter

    systolic_array #(.N(N)) dut (            // place the array, set its size to N
        .clk(clk), .rst(rst), .a_flat(a_flat), .b_flat(b_flat), .c_flat(c_flat));

    always #5 clk = ~clk;                    // clock flips every 5 units (rising edges at 5, 15, 25, ...)

    initial cycles = 0;                      // start the clock counter at 0
    always @(posedge clk) cycles = cycles + 1;   // count every rising edge

    initial begin
        // ----- fill A and B with fixed, repeatable values -----
        for (i = 0; i < M*K; i = i + 1) A[i] = ((i*7 + 3) % 19) - 9;    // values from -9 to 9
        for (i = 0; i < K*P; i = i + 1) B[i] = ((i*5 + 1) % 23) - 11;   // values from -11 to 11
        A[0] = 127;  B[0] = -128;            // two extreme values on purpose

        // ----- go through every output tile -----
        for (tr = 0; tr < M/N; tr = tr + 1)          // tile row: 0 and 1 (since 8/4 = 2)
            for (tc = 0; tc < P/N; tc = tc + 1) begin // tile column: 0, 1, 2 (since 12/4 = 3)

                // STEP 1: clear the array
                @(negedge clk) rst = 1;              // at a falling edge, press reset
                a_flat = 0;  b_flat = 0;             // feed zeros while resetting
                @(negedge clk) rst = 0;              // next falling edge: one rising edge passed, array is cleared

                // STEP 2: feed T clocks of skewed data
                for (t = 0; t < T; t = t + 1) begin
                    for (i = 0; i < N; i = i + 1) begin          // each row of the tile
                        k = t - i;                               // row i starts i clocks late
                        if (k >= 0 && k < K)
                            a_flat[8*i +: 8] = A[(tr*N + i)*K + k];   // A[row of this tile][k]
                        else
                            a_flat[8*i +: 8] = 0;                // nothing yet or nothing left
                    end
                    for (j = 0; j < N; j = j + 1) begin          // each column of the tile
                        k = t - j;                               // column j starts j clocks late
                        if (k >= 0 && k < K)
                            b_flat[8*j +: 8] = B[k*P + tc*N + j];     // B[k][column of this tile]
                        else
                            b_flat[8*j +: 8] = 0;
                    end
                    @(negedge clk);                  // one rising edge happens here and captures these inputs
                end

                // STEP 3: collect the 16 results into their place in the big C
                for (i = 0; i < N; i = i + 1)
                    for (j = 0; j < N; j = j + 1)
                        C_hw[(tr*N + i)*P + tc*N + j] = c_flat[32*(i*N + j) +: 32];
            end

        // ----- check the whole C against a plain triple loop -----
        errors = 0;
        for (i = 0; i < M; i = i + 1)
            for (j = 0; j < P; j = j + 1) begin
                exp_val = 0;
                for (k = 0; k < K; k = k + 1)
                    exp_val = exp_val + A[i*K + k] * B[k*P + j];   // C[i][j] = sum of A[i][k]*B[k][j]
                if (C_hw[i*P + j] !== exp_val) begin
                    errors = errors + 1;                           // count the mismatch
                    $display("MISMATCH C[%0d][%0d]: hw=%0d expected=%0d", i, j, C_hw[i*P + j], exp_val);
                end
            end

        $display("tiles: %0d, clocks per tile: %0d, compute clocks: %0d", (M/N)*(P/N), T, (M/N)*(P/N)*T);
        $display("total clocks used (including resets): %0d", cycles);
        if (errors == 0) $display("PASS: all %0d outputs match", M*P);
        else             $display("FAIL: %0d mismatches", errors);
        $finish;                                 // stop the simulation
    end
endmodule

module tb_sweep;
    parameter N = 4;                          // grid side; we choose it when compiling
    localparam M = 100;                       // images
    localparam K1 = 784, P1 = 64;             // layer 1: 784 in, 64 neurons
    localparam K2 = 64,  P2 = 10;             // layer 2: 64 in, 10 neurons
    localparam MPAD  = ((M  + N - 1) / N) * N;   // images rounded up to a multiple of N
    localparam P1PAD = ((P1 + N - 1) / N) * N;   // layer 1 neurons rounded up
    localparam P2PAD = ((P2 + N - 1) / N) * N;   // layer 2 neurons rounded up
    localparam T1 = K1 + 2*(N-1);             // clocks per tile, layer 1
    localparam T2 = K2 + 2*(N-1);             // clocks per tile, layer 2

    reg clk = 0;                              // clock we create
    reg rst = 1;                              // reset, starts pressed
    reg [8*N-1:0]     a_flat = 0;             // packed left inputs
    reg [8*N-1:0]     b_flat = 0;             // packed top inputs
    wire [32*N*N-1:0] c_flat;                 // packed results

    reg signed [7:0]  X    [0:M*K1-1];        // pixels           (x_q.hex)
    reg signed [7:0]  W1   [0:P1*K1-1];       // layer 1 weights  (w1.hex)
    reg signed [31:0] B1   [0:P1-1];          // layer 1 biases   (b1.hex)
    reg signed [31:0] EXP1 [0:M*P1-1];        // expected layer 1 totals (acc1.hex)
    reg        [7:0]  EXPH [0:M*P1-1];        // expected hidden values  (h_q.hex)
    reg signed [7:0]  W2   [0:P2*K2-1];       // layer 2 weights  (w2.hex)
    reg signed [31:0] B2   [0:P2-1];          // layer 2 biases   (b2.hex)
    reg signed [31:0] EXP2 [0:M*P2-1];        // expected layer 2 scores (acc2.hex)
    reg        [3:0]  EXPP [0:M-1];           // expected digits  (pred.hex)

    reg signed [31:0] ACC1 [0:M*P1-1];        // our layer 1 totals
    reg        [7:0]  H    [0:M*P1-1];        // our hidden values
    reg signed [31:0] ACC2 [0:M*P2-1];        // our layer 2 scores

    reg signed [31:0] rq_in = 0;              // requant block input
    wire        [7:0] rq_out;                 // requant block output
    reg  [32*P2-1:0]  scores = 0;             // 10 scores glued together
    wire        [3:0] best;                   // argmax result

    integer i, j, k, n, t, tr, tc, img;       // loop counters
    integer got, err1, err2, err3, err4;      // hardware value and error counters
    integer cycles, cyc1, counting;           // clock counter, layer 1 clocks, on/off flag
    integer total, useful;                    // total clocks, useful multiply-adds
    real    util;                             // utilization in percent

    systolic_array #(.N(N)) dut (.clk(clk), .rst(rst), .a_flat(a_flat), .b_flat(b_flat), .c_flat(c_flat));
    requant rq (.acc(rq_in), .h(rq_out));     // requantization block
    argmax10 am (.scores_flat(scores), .idx(best));   // argmax block

    always #5 clk = ~clk;                     // clock flips every 5 units

    initial begin cycles = 0; counting = 0; end                 // counter starts at 0, switched off
    always @(posedge clk) if (counting) cycles = cycles + 1;    // count edges only while the array runs

    initial begin
        $readmemh("vectors/x_q.hex", X);   $readmemh("vectors/w1.hex", W1);
        $readmemh("vectors/b1.hex", B1);   $readmemh("vectors/acc1.hex", EXP1);
        $readmemh("vectors/h_q.hex", EXPH);
        $readmemh("vectors/w2.hex", W2);   $readmemh("vectors/b2.hex", B2);
        $readmemh("vectors/acc2.hex", EXP2);  $readmemh("vectors/pred.hex", EXPP);
        err1 = 0; err2 = 0; err3 = 0; err4 = 0;

        // ================= LAYER 1 =================
        counting = 1;
        for (tr = 0; tr < MPAD/N; tr = tr + 1)
            for (tc = 0; tc < P1PAD/N; tc = tc + 1) begin
                @(negedge clk) rst = 1;  a_flat = 0;  b_flat = 0;    // clear the array
                @(negedge clk) rst = 0;
                for (t = 0; t < T1; t = t + 1) begin                // feed skewed data
                    for (i = 0; i < N; i = i + 1) begin
                        k = t - i;  img = tr*N + i;                 // img = which image this row is
                        if (k >= 0 && k < K1 && img < M) a_flat[8*i +: 8] = X[img*K1 + k];
                        else                             a_flat[8*i +: 8] = 0;    // padding rows get zeros
                    end
                    for (j = 0; j < N; j = j + 1) begin
                        k = t - j;  n = tc*N + j;                   // n = which neuron this column is
                        if (k >= 0 && k < K1 && n < P1) b_flat[8*j +: 8] = W1[n*K1 + k];
                        else                            b_flat[8*j +: 8] = 0;     // padding columns get zeros
                    end
                    @(negedge clk);
                end
                for (i = 0; i < N; i = i + 1)                       // collect, add bias, check
                    for (j = 0; j < N; j = j + 1) begin
                        img = tr*N + i;  n = tc*N + j;
                        if (img < M && n < P1) begin                // ignore padding
                            got = c_flat[32*(i*N + j) +: 32] + B1[n];
                            ACC1[img*P1 + n] = got;
                            if (got !== EXP1[img*P1 + n]) err1 = err1 + 1;
                        end
                    end
            end
        counting = 0;  cyc1 = cycles;  cycles = 0;       // stop counting, save layer 1 clocks

        // ================= REQUANT =================
        for (i = 0; i < M*P1; i = i + 1) begin
            rq_in = ACC1[i];  #1;
            H[i] = rq_out;
            if (rq_out !== EXPH[i]) err2 = err2 + 1;
        end
        #2;

        // ================= LAYER 2 =================
        counting = 1;
        for (tr = 0; tr < MPAD/N; tr = tr + 1)
            for (tc = 0; tc < P2PAD/N; tc = tc + 1) begin
                @(negedge clk) rst = 1;  a_flat = 0;  b_flat = 0;
                @(negedge clk) rst = 0;
                for (t = 0; t < T2; t = t + 1) begin
                    for (i = 0; i < N; i = i + 1) begin
                        k = t - i;  img = tr*N + i;
                        if (k >= 0 && k < K2 && img < M) a_flat[8*i +: 8] = H[img*K2 + k];
                        else                             a_flat[8*i +: 8] = 0;
                    end
                    for (j = 0; j < N; j = j + 1) begin
                        k = t - j;  n = tc*N + j;
                        if (k >= 0 && k < K2 && n < P2) b_flat[8*j +: 8] = W2[n*K2 + k];
                        else                            b_flat[8*j +: 8] = 0;
                    end
                    @(negedge clk);
                end
                for (i = 0; i < N; i = i + 1)
                    for (j = 0; j < N; j = j + 1) begin
                        img = tr*N + i;  n = tc*N + j;
                        if (img < M && n < P2) begin
                            got = c_flat[32*(i*N + j) +: 32] + B2[n];
                            ACC2[img*P2 + n] = got;
                            if (got !== EXP2[img*P2 + n]) err3 = err3 + 1;
                        end
                    end
            end
        counting = 0;

        // ================= ARGMAX =================
        for (img = 0; img < M; img = img + 1) begin
            for (n = 0; n < P2; n = n + 1) scores[32*n +: 32] = ACC2[img*P2 + n];
            #1;
            if (best !== EXPP[img]) err4 = err4 + 1;
        end

        // ================= REPORT =================
        total  = cyc1 + cycles;
        useful = M * (K1*P1 + K2*P2);                  // useful multiply-adds for all images
        util   = 100.0 * useful / (total * N * N);     // percent of PE-clocks doing useful work
        $display("N = %0d (%0d PEs)", N, N*N);
        $display("errors: layer1=%0d hidden=%0d layer2=%0d digits=%0d", err1, err2, err3, err4);
        $display("clocks: layer 1 = %0d, layer 2 = %0d, total = %0d, per image = %0d",
                 cyc1, cycles, total, total / M);
        $display("utilization = %0.1f%%", util);
        if (err1 + err2 + err3 + err4 == 0) $display("PASS");
        else                                $display("FAIL");
        $finish;
    end
endmodule

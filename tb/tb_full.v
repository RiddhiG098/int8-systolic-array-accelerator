module tb_full;
    localparam N = 4;                        // grid side
    localparam M = 100;                      // images
    localparam K1 = 784, P1 = 64;            // layer 1: 784 pixels in, 64 neurons out
    localparam K2 = 64,  P2 = 10;            // layer 2: 64 hidden values in, 10 neurons out
    localparam P2PAD = 12;                   // 10 padded up to a multiple of 4
    localparam T1 = K1 + 2*(N-1);            // clocks per tile, layer 1 (790)
    localparam T2 = K2 + 2*(N-1);            // clocks per tile, layer 2 (70)

    reg clk = 0;                             // clock we create
    reg rst = 1;                             // reset, starts pressed
    reg [8*N-1:0]     a_flat = 0;            // packed left inputs
    reg [8*N-1:0]     b_flat = 0;            // packed top inputs
    wire [32*N*N-1:0] c_flat;                // packed results

    reg signed [7:0]  X    [0:M*K1-1];       // pixels            (x_q.hex)
    reg signed [7:0]  W1   [0:P1*K1-1];      // layer 1 weights   (w1.hex)
    reg signed [31:0] B1   [0:P1-1];         // layer 1 biases    (b1.hex)
    reg signed [31:0] EXP1 [0:M*P1-1];       // expected layer 1 totals (acc1.hex)
    reg        [7:0]  EXPH [0:M*P1-1];       // expected hidden values  (h_q.hex)
    reg signed [7:0]  W2   [0:P2*K2-1];      // layer 2 weights   (w2.hex)
    reg signed [31:0] B2   [0:P2-1];         // layer 2 biases    (b2.hex)
    reg signed [31:0] EXP2 [0:M*P2-1];       // expected layer 2 scores (acc2.hex)
    reg        [3:0]  EXPP [0:M-1];          // expected digits   (pred.hex)

    reg signed [31:0] ACC1 [0:M*P1-1];       // our layer 1 totals (hardware + bias)
    reg        [7:0]  H    [0:M*P1-1];       // our hidden values (after requant)
    reg signed [31:0] ACC2 [0:M*P2-1];       // our layer 2 scores

    reg signed [31:0] rq_in = 0;             // input of the requant block
    wire        [7:0] rq_out;                // output of the requant block
    reg  [32*P2-1:0]  scores = 0;            // 10 scores glued together, for argmax
    wire        [3:0] best;                  // argmax result

    integer i, j, k, n, t, tr, tc, img;      // loop counters
    integer got, err1, err2, err3, err4;     // hardware value, and one error counter per stage
    integer cycles, cyc1, counting;          // clock counter, layer 1 clocks, on/off flag

    systolic_array #(.N(N)) dut (.clk(clk), .rst(rst), .a_flat(a_flat), .b_flat(b_flat), .c_flat(c_flat));
    requant rq (.acc(rq_in), .h(rq_out));    // your requant block (M0 = 5911, shift = 24)
    argmax10 am (.scores_flat(scores), .idx(best));   // the argmax block

    always #5 clk = ~clk;                    // clock flips every 5 units

    initial begin cycles = 0; counting = 0; end                 // counter starts at 0, switched off
    always @(posedge clk) if (counting) cycles = cycles + 1;    // count edges only while the array runs

    initial begin
        $readmemh("vectors/x_q.hex", X);   $readmemh("vectors/w1.hex", W1);
        $readmemh("vectors/b1.hex", B1);   $readmemh("vectors/acc1.hex", EXP1);
        $readmemh("vectors/h_q.hex", EXPH);
        $readmemh("vectors/w2.hex", W2);   $readmemh("vectors/b2.hex", B2);
        $readmemh("vectors/acc2.hex", EXP2);  $readmemh("vectors/pred.hex", EXPP);
        err1 = 0; err2 = 0; err3 = 0; err4 = 0;

        // ================= LAYER 1 (array) =================
        counting = 1;                                   // start counting array clocks
        for (tr = 0; tr < M/N; tr = tr + 1)
            for (tc = 0; tc < P1/N; tc = tc + 1) begin
                @(negedge clk) rst = 1;  a_flat = 0;  b_flat = 0;   // clear the array
                @(negedge clk) rst = 0;
                for (t = 0; t < T1; t = t + 1) begin               // feed skewed data
                    for (i = 0; i < N; i = i + 1) begin
                        k = t - i;
                        if (k >= 0 && k < K1) a_flat[8*i +: 8] = X[(tr*N + i)*K1 + k];
                        else                  a_flat[8*i +: 8] = 0;
                    end
                    for (j = 0; j < N; j = j + 1) begin
                        k = t - j;
                        if (k >= 0 && k < K1) b_flat[8*j +: 8] = W1[(tc*N + j)*K1 + k];
                        else                  b_flat[8*j +: 8] = 0;
                    end
                    @(negedge clk);
                end
                for (i = 0; i < N; i = i + 1)                      // collect, add bias, store, check
                    for (j = 0; j < N; j = j + 1) begin
                        got = c_flat[32*(i*N + j) +: 32] + B1[tc*N + j];
                        ACC1[(tr*N + i)*P1 + tc*N + j] = got;
                        if (got !== EXP1[(tr*N + i)*P1 + tc*N + j]) err1 = err1 + 1;
                    end
            end
        counting = 0;  cyc1 = cycles;  cycles = 0;      // stop counting, save layer 1 clocks

        // ================= REQUANT (your block) =================
        for (i = 0; i < M*P1; i = i + 1) begin
            rq_in = ACC1[i];  #1;                        // apply one total, let the block settle
            H[i] = rq_out;                               // keep the result: it is layer 2's input
            if (rq_out !== EXPH[i]) err2 = err2 + 1;     // compare with Python's h_q
        end
        #2;                                              // small offset so clock phases line up

        // ================= LAYER 2 (array again) =================
        counting = 1;
        for (tr = 0; tr < M/N; tr = tr + 1)
            for (tc = 0; tc < P2PAD/N; tc = tc + 1) begin
                @(negedge clk) rst = 1;  a_flat = 0;  b_flat = 0;
                @(negedge clk) rst = 0;
                for (t = 0; t < T2; t = t + 1) begin
                    for (i = 0; i < N; i = i + 1) begin
                        k = t - i;
                        if (k >= 0 && k < K2) a_flat[8*i +: 8] = H[(tr*N + i)*K2 + k];   // hidden value k of image
                        else                  a_flat[8*i +: 8] = 0;
                    end
                    for (j = 0; j < N; j = j + 1) begin
                        k = t - j;  n = tc*N + j;                 // n = which neuron this column is
                        if (k >= 0 && k < K2 && n < P2) b_flat[8*j +: 8] = W2[n*K2 + k];
                        else                            b_flat[8*j +: 8] = 0;   // padding columns get zeros
                    end
                    @(negedge clk);
                end
                for (i = 0; i < N; i = i + 1)
                    for (j = 0; j < N; j = j + 1) begin
                        n = tc*N + j;
                        if (n < P2) begin                          // ignore the 2 padding columns
                            got = c_flat[32*(i*N + j) +: 32] + B2[n];
                            ACC2[(tr*N + i)*P2 + n] = got;
                            if (got !== EXP2[(tr*N + i)*P2 + n]) err3 = err3 + 1;
                        end
                    end
            end
        counting = 0;                                    // cycles now holds the layer 2 clocks

        // ================= ARGMAX =================
        for (img = 0; img < M; img = img + 1) begin
            for (n = 0; n < P2; n = n + 1) scores[32*n +: 32] = ACC2[img*P2 + n];   // glue 10 scores
            #1;
            if (best !== EXPP[img]) err4 = err4 + 1;     // compare with Python's predicted digit
        end

        // ================= REPORT =================
        $display("layer 1 totals wrong : %0d / %0d", err1, M*P1);
        $display("hidden values wrong  : %0d / %0d", err2, M*P1);
        $display("layer 2 scores wrong : %0d / %0d", err3, M*P2);
        $display("digits wrong         : %0d / %0d", err4, M);
        $display("clocks: layer 1 = %0d, layer 2 = %0d, total = %0d, per image = %0d",
                 cyc1, cycles, cyc1 + cycles, (cyc1 + cycles) / M);
        if (err1 + err2 + err3 + err4 == 0) $display("PASS: full network matches Python on all %0d images", M);
        else                                $display("FAIL");
        $finish;
    end
endmodule

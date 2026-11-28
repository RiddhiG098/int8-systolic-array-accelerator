module tb_systolic_array;
    localparam N = 4;                        // grid size, must match the DUT setting

    reg clk = 0;                             // clock we create
    reg rst = 1;                             // reset starts pressed
    reg [8*N-1:0]    a_flat = 0;             // packed left inputs, which we drive
    reg [8*N-1:0]    b_flat = 0;             // packed top inputs, which we drive
    wire [32*N*N-1:0] c_flat;                // packed results, which we watch

    reg signed [7:0] A [0:N*N-1];            // matrix A, stored row by row (16 numbers)
    reg signed [7:0] B [0:N*N-1];            // matrix B, stored row by row (16 numbers)
    integer i, j, k, t;                      // loop counters
    integer exp_val, got_val, errors;        // expected value, hardware value, error count

    systolic_array #(.N(N)) dut (            // place the array; .N(N) sets its size
        .clk(clk), .rst(rst), .a_flat(a_flat), .b_flat(b_flat), .c_flat(c_flat));

    always #5 clk = ~clk;                    // clock flips every 5 units; edges at 5, 15, 25, ...

    initial begin
        $dumpfile("wave_sa.vcd");            // waveform file
        $dumpvars(0, tb_systolic_array);     // record all signals

        // ----- fill the matrices with fixed, repeatable values -----
        for (i = 0; i < N*N; i = i + 1) begin
            A[i] = ((i*7 + 3) % 19) - 9;     // values between -9 and 9
            B[i] = ((i*5 + 1) % 23) - 11;    // values between -11 and 11
        end
        A[0] = 127;   B[0] = -128;           // add two extreme values on purpose

        $display("Matrix A:");
        for (i = 0; i < N; i = i + 1)
            $display("%4d %4d %4d %4d", A[i*N], A[i*N+1], A[i*N+2], A[i*N+3]);
        $display("Matrix B:");
        for (i = 0; i < N; i = i + 1)
            $display("%4d %4d %4d %4d", B[i*N], B[i*N+1], B[i*N+2], B[i*N+3]);

        // ----- reset, then release away from a clock edge -----
        repeat (2) @(posedge clk);           // hold reset for 2 clock edges
        @(negedge clk) rst = 0;              // release reset on a falling edge (safe, not on a rising edge)

        // ----- feed the skewed data: 3N-2 = 10 clocks -----
        for (t = 0; t < 3*N - 2; t = t + 1) begin
            for (i = 0; i < N; i = i + 1) begin          // row i starts i clocks late
                k = t - i;                               // which element of row i is due now
                if (k >= 0 && k < N) a_flat[8*i +: 8] = A[i*N + k];
                else                 a_flat[8*i +: 8] = 0;   // nothing yet / nothing left
            end
            for (j = 0; j < N; j = j + 1) begin          // column j starts j clocks late
                k = t - j;                               // which element of column j is due now
                if (k >= 0 && k < N) b_flat[8*j +: 8] = B[k*N + j];
                else                 b_flat[8*j +: 8] = 0;
            end
            @(negedge clk);                  // a rising edge happens in between and captures these inputs
        end

        // ----- check every result against a plain triple loop -----
        errors = 0;
        for (i = 0; i < N; i = i + 1)
            for (j = 0; j < N; j = j + 1) begin
                exp_val = 0;
                for (k = 0; k < N; k = k + 1)
                    exp_val = exp_val + A[i*N + k] * B[k*N + j];   // C[i][j] = sum of A[i][k]*B[k][j]
                got_val = c_flat[32*(i*N + j) +: 32];              // the hardware's answer
                $display("C[%0d][%0d] = %0d (expected %0d)", i, j, got_val, exp_val);
                if (got_val !== exp_val) errors = errors + 1;      // count mismatches
            end

        if (errors == 0) $display("PASS: all %0d outputs match", N*N);
        else             $display("FAIL: %0d mismatches", errors);
        $finish;
    end
endmodule

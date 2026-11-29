module argmax10 (
    input  wire [319:0] scores_flat,   // 10 scores of 32 bits glued together: score n at [32*n +: 32]
    output reg  [3:0]   idx            // position of the biggest score (0..9)
);

    integer n;                          // loop counter
    reg signed [31:0] best;             // biggest score seen so far
    reg signed [31:0] s;                // the score being looked at

    always @* begin                     // recompute whenever the input changes (no clock: combinational)
        best = scores_flat[31:0];       // start with score 0
        idx  = 4'd0;                    // ...whose position is 0
        for (n = 1; n < 10; n = n + 1) begin      // look at scores 1 to 9
            s = scores_flat[32*n +: 32];          // pick out score n
            if (s > best) begin                   // strictly bigger than the best so far?
                best = s;                         // then it's the new best
                idx  = n;                         // and remember its position
            end
        end
    end

endmodule

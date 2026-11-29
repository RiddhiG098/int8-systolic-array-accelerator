module tb_requant;
    reg  signed [31:0] acc = 0;               // the input we control
    wire        [7:0]  h;                     // the output we watch

    reg signed [31:0] ACC  [0:6399];          // 6400 layer 1 totals from Python (100 images x 64 neurons)
    reg        [7:0]  EXPH [0:6399];          // 6400 expected outputs from Python
    integer i, errors;                        // loop counter and error count

    requant dut (.acc(acc), .h(h));           // place the block under test

    initial begin
        $readmemh("vectors/acc1.hex", ACC);   // load the layer 1 totals
        $readmemh("vectors/h_q.hex", EXPH);   // load the expected outputs
        errors = 0;                           // no errors yet

        for (i = 0; i < 6400; i = i + 1) begin
            acc = ACC[i];                     // apply one total
            #1;                               // wait 1 time unit for the output to settle
            if (h !== EXPH[i]) begin          // compare with Python's answer
                errors = errors + 1;
                if (errors <= 10)             // print only the first 10 mismatches
                    $display("MISMATCH i=%0d acc=%0d hw=%0d expected=%0d", i, acc, h, EXPH[i]);
            end
        end

        // ----- hand-picked cases -----
        acc = -5;          #1; if (h !== 8'd0)   begin errors = errors + 1; $display("FAIL: acc=-5"); end
        acc = 0;           #1; if (h !== 8'd0)   begin errors = errors + 1; $display("FAIL: acc=0"); end
        acc = 100000;      #1; if (h !== 8'd35)  begin errors = errors + 1; $display("FAIL: acc=100000 got %0d", h); end
        acc = 360000;      #1; if (h !== 8'd127) begin errors = errors + 1; $display("FAIL: acc=360000 got %0d", h); end
        acc = 12645136;    #1; if (h !== 8'd127) begin errors = errors + 1; $display("FAIL: worst case got %0d", h); end

        if (errors == 0) $display("PASS: 6400 outputs match h_q.hex, hand-picked cases OK");
        else             $display("FAIL: %0d errors", errors);
        $finish;                              // stop the simulation
    end
endmodule

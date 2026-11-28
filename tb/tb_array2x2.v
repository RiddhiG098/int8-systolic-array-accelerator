module tb_array2x2;                       // testbench: no pins
    reg clk = 0;                          // clock we create
    reg rst = 1;                          // reset starts pressed
    reg signed [7:0] a0 = 0, a1 = 0;      // left inputs, which we control
    reg signed [7:0] b0 = 0, b1 = 0;      // top inputs, which we control
    wire signed [31:0] c00, c01, c10, c11; // outputs we watch

    array2x2 dut (.clk(clk), .rst(rst), .a0(a0), .a1(a1), .b0(b0), .b1(b1),
                  .c00(c00), .c01(c01), .c10(c10), .c11(c11)); // place the array

    always #5 clk = ~clk;                 // clock flips every 5 units: edges at 5, 15, 25, ...

    initial begin
        $dumpfile("wave_arr.vcd");        // waveform file
        $dumpvars(0, tb_array2x2);        // record all signals
        $monitor("time=%0d | c00=%0d c01=%0d c10=%0d c11=%0d", $time, c00, c01, c10, c11); // print on change

        #12 rst = 0;                      // release reset at time 12
        a0 = 1;  a1 = 0;  b0 = 5;  b1 = 0;   // clock 0 (captured at edge 15)
        #10 a0 = -2; a1 = 3;  b0 = 7;  b1 = 6;   // clock 1 (edge 25)
        #10 a0 = 0;  a1 = 4;  b0 = 0;  b1 = -8;  // clock 2 (edge 35)
        #10 a0 = 0;  a1 = 0;  b0 = 0;  b1 = 0;   // clock 3 (edge 45): nothing left to feed
        #10;                              // wait so the last edge's result settles (time 52)

        if (c00 === -32'sd9 && c01 === 32'sd22 && c10 === 32'sd43 && c11 === -32'sd14)
            $display("PASS: C = [[-9, 22], [43, -14]]");     // all four match
        else
            $display("FAIL: c00=%0d c01=%0d c10=%0d c11=%0d", c00, c01, c10, c11);
        $finish;                          // stop
    end
endmodule

module tb_mac;                        // testbench: no pins, it only drives and watches
    reg clk = 0;                      // clock we create, starts at 0
    reg rst = 1;                      // reset starts pressed
    reg signed [7:0]  a = 0;          // input a, which we control
    reg signed [7:0]  b = 0;          // input b, which we control
    wire signed [31:0] acc;           // output we only watch

    mac dut (.clk(clk), .rst(rst), .a(a), .b(b), .acc(acc));  // place the MAC inside; dut = device under test

    always #5 clk = ~clk;             // flip the clock every 5 time units (full cycle = 10)

    initial begin                     // runs once, like a script
        $dumpfile("wave_mac.vcd");    // save the waveform in this file
        $dumpvars(0, tb_mac);         // record every signal in this testbench
        $monitor("time=%0d a=%0d b=%0d acc=%0d", $time, a, b, acc); // print a line whenever any signal changes

        #12 rst = 0;                  // at time 12 release reset
        a = 3;    b = 4;              // product +12
        #10 a = -5;   b = 6;          // product -30  (negative weight)
        #10 a = 127;  b = 127;        // product 16129 (largest possible)
        #10 a = -128; b = 127;        // product -16256 (most negative)
        #10 a = 0;    b = 50;         // product 0 (acc should not change)
        #10 $finish;                  // stop the simulation
    end
endmodule

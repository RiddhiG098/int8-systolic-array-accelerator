module tb_pe;                         // testbench: no pins
    reg clk = 0;                      // clock we create
    reg rst = 1;                      // reset starts pressed
    reg signed [7:0]  a_in = 0;       // input a, which we control
    reg signed [7:0]  b_in = 0;       // input b, which we control
    wire signed [7:0] a_out;          // we only watch these
    wire signed [7:0] b_out;
    wire signed [31:0] acc;

    pe dut (.clk(clk), .rst(rst), .a_in(a_in), .b_in(b_in),
            .a_out(a_out), .b_out(b_out), .acc(acc)); // place the PE inside

    always #5 clk = ~clk;             // clock flips every 5 units (edges at 5, 15, 25, ...)

    initial begin
        $dumpfile("wave_pe.vcd");     // waveform file
        $dumpvars(0, tb_pe);          // record all signals
        $monitor("time=%0d a_in=%0d b_in=%0d | a_out=%0d b_out=%0d acc=%0d",
                 $time, a_in, b_in, a_out, b_out, acc);  // print on every change

        #12 rst = 0;                  // release reset at time 12
        a_in = 3;  b_in = 4;          // product +12
        #10 a_in = -5; b_in = 6;      // product -30
        #10 a_in = 2;  b_in = -7;     // product -14
        #10 a_in = 0;  b_in = 0;      // product 0
        #10;                          // wait one more step so acc settles
        if (acc === -32'sd32) $display("PASS: acc = -32");   // self-check
        else                  $display("FAIL: acc = %0d", acc);
        $finish;                      // stop
    end
endmodule

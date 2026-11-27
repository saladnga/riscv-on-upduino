// Tests the SoC from its pin: decodes uart_tx like a real
// receiver and checks the CPU printed "Hello from RISC-V!\r\n".
// Prints PASS, or FAIL on a wrong character, bad framing, or a timeout

`timescale 1ns/1ps
`default_nettype none

module soc_tb;
    reg clk = 0;
    reg resetn = 0;
    wire [2:0] led;
    wire uart_tx;

    // Device under test
    soc dut (
        .clk(clk),
        .resetn(resetn),
        .led(led),
        .uart_tx(uart_tx)
    );

    // UART settings: must match soc.v
    localparam CLKS_PER_BIT = 104;

    // Expected message (18 chars + \r\n)
    localparam N = 20;
    reg [8*N-1:0] expected = {"Hello from RISC-V!", 8'h0d, 8'h0a};

    // Clock: one tick every 2 ns
    always #1 clk = ~clk;

    // Record the waveform, hold reset for 20 ns, then release the CPU
    initial begin
        $dumpfile("soc.vcd");
        $dumpvars(0, soc_tb);
        #20 resetn = 1;
    end

    reg [7:0] ch;
    integer i, k;

    // Receiver: decode each byte from uart_tx, sampling mid-bit, and compare
    initial begin
        @(posedge resetn);
        for (k=0; k<N; k=k+1) begin
            @(negedge uart_tx);

            repeat (CLKS_PER_BIT/2) @(posedge clk);
            if (uart_tx != 0) begin
                $fatal(1, "FAIL: bad start bit at char %0d", k);
            end

            for (i=0; i<8; i=i+1) begin
                repeat (CLKS_PER_BIT) @(posedge clk);
                ch[i] = uart_tx;
            end

            repeat (CLKS_PER_BIT) @(posedge clk);
            if (uart_tx != 1) begin
                $fatal(1, "FAIL: bad stop bit at char %0d", k);
            end

            if (ch != expected[8*(N-1-k) +:8]) begin
                $fatal(1, "FAIL: char %0d expected %c, saw %c",
                k, expected[8*(N-1-k) +:8], ch);
            end else begin
                $write("%c", ch);
            end
        end

        $display("PASS: UART printed the message");
        $finish;
    end

    // Timeout: FAIL if PASS hasn't happened by 200,000 ns
    initial begin
        #200000 $fatal(1, "FAIL: timeout, no UART message.");
    end

endmodule

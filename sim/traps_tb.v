// Tests the Phase 8 demo from the UART pin: decodes uart_tx like a real receiver and checks
// the three lines of one loop. '#' in the expected text matches any character: the cycle count
// and mepc depend on the compiler, so they are not checked here.
// Prints PASS, or FAIL on a wrong character, bad framing, or a timeout

`timescale 1ns/1ps
`default_nettype none

module soc_tb;
    reg clk = 0;
    reg resetn = 0;
    wire [2:0] led;
    wire uart_tx;

    // Device under test
    soc #(.FIRMWARE("build/sim/traps.hex")) dut (
        .clk(clk),
        .resetn(resetn),
        .led(led),
        .uart_tx(uart_tx)
    );

    // UART settings: must match soc.v
    localparam CLKS_PER_BIT = 104;

    // Expected text: 3 lines, each ending in \r\n
    localparam N = 39 + 52 + 16;
    reg [8*N-1:0] expected = {"fib(24) = 0000b520 in ######## cycles", 8'h0d, 8'h0a,
                              "trap: mcause=00000002 mepc=######## mtval=ffffffff", 8'h0d, 8'h0a,
                              "back from trap", 8'h0d, 8'h0a};

    // Clock: one tick every 2 ns
    always #1 clk = ~clk;

    // Record the waveform, hold reset for 20 ns, then release the CPU
    initial begin
        $dumpfile("build/sim/traps.vcd");
        $dumpvars(0, soc_tb);
        #20 resetn = 1;
    end

    // ch: byte being received; e: expected byte; i: bit number; k: char number
    reg [7:0] ch, e;
    integer i, k;

    // Receiver: decode each byte from uart_tx, sampling mid-bit, and compare
    initial begin
        @(posedge resetn);
        for (k = 0; k < N; k = k + 1) begin
            // Line falls from 1 to 0: a start bit begins
            @(negedge uart_tx);

            // Half a bit later: middle of the start bit, must still be 0
            repeat (CLKS_PER_BIT/2) @(posedge clk);
            if (uart_tx != 0) begin
                $fatal(1, "FAIL: bad start bit at char %0d", k);
            end

            // 8 data bits, LSB first, each one bit time later (still mid-bit)
            for (i = 0; i < 8; i = i + 1) begin
                repeat (CLKS_PER_BIT) @(posedge clk);
                ch[i] = uart_tx;
            end

            repeat (CLKS_PER_BIT) @(posedge clk);
            if (uart_tx != 1) begin
                $fatal(1, "FAIL: bad stop bit at char %0d", k);
            end

            // Compare with char k (the first char sits in the top 8 bits); '#' matches anything
            e = expected[8*(N-1-k) +: 8];
            if (e != "#" && ch != e) begin
                $fatal(1, "FAIL: char %0d expected %c, saw %c", k, e, ch);
            end
            $write("%c", ch);
        end

        $display("PASS: fib timed with mcycle, illegal instruction trapped and returned");
        $finish;
    end

    // Timeout: FAIL if PASS hasn't happened by 2,000,000 ns
    initial begin
        #2000000 $fatal(1, "FAIL: timeout, no UART message.");
    end

endmodule
// Tests uart_tx alone: sends 'A' (0x41) and checks each bit of the 
// frame mid-bit, then that busy drops. 
// Prints PASS, or FAIL on a wrong bit or a timeout.

`timescale 1ns/1ps
`default_nettype none

module uart_tx_tb;
    reg clk = 0;
    reg start = 0;
    reg [7:0] data;
    wire tx;
    wire busy;

    // i: bit number; expected: the 10 bits we expect on tx
    integer i;
    reg [9:0] expected;

    // Device under test: 4 clocks per bit instead of 104, so the test is short
    uart_tx #(.CLKS_PER_BIT(4)) dut (
        .clk(clk),
        .start(start),
        .data(data),
        .tx(tx),
        .busy(busy)
    );

    // Clock: one tick every 2 ns
    always #1 clk = ~clk;

    initial begin
        $dumpfile("build/uart_tx.vcd");
        $dumpvars(0, uart_tx_tb);

        // Byte to send: 'A' = 0x41
        data = 8'b0100_0001;

        // One-clock start pulse, the same as soc.v gives on a write
        @(posedge clk);
        start <= 1'b1;
        @(posedge clk);
        start <= 1'b0;

        // The frame tx should send, bit 0 first: start 0, data, stop 1
        expected = {1'b1, data, 1'b0};

        // Wait half a bit (2 clocks) to reach the middle of the start bit, then check the 10 bits in order: start, 8 data bits LSB first, stop
        repeat (2) @(posedge clk);
        for (i=0; i<10; i=i+1) begin
            if (tx == expected[i]) begin
                $display("bit %0d ok: tx = %b", i, tx);
            end else begin
                $fatal(1, "FAIL at bit %0d: tx = %b, expected %b", i, tx, expected[i]);
            end

            // Wait one bit time (4 clocks): middle of the next bit
            repeat (4) @(posedge clk);
        end

        // The stop bit has ended, so busy must be back to 0
        if (busy) begin
            $fatal(1, "FAIL: busy still 1 after the stop bit");
        end else begin
            $display("PASS: uart_tx sent 0x41 correctly");
            $finish;
        end
    end

    // Timeout: FAIL if PASS hasn't happened by 1,000 ns
    initial begin
        #1000 $fatal(1, "FAIL: timeout.");
    end
endmodule

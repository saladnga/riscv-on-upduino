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

    integer i;
    reg [9:0] expected;

    uart_tx #(.CLKS_PER_BIT(4)) dut (
        .clk(clk),
        .start(start),
        .data(data),
        .tx(tx),
        .busy(busy)
    );

    always #1 clk = ~clk;

    initial begin
        $dumpfile("uart_tx.vcd");
        $dumpvars(0, uart_tx_tb);

        data = 8'b0100_0001;

        @(posedge clk);
        start <= 1'b1;
        @(posedge clk);
        start <= 1'b0;

        expected = {1'b1, data, 1'b0};

        repeat (2) @(posedge clk);
        for (i=0; i<10; i=i+1) begin
            if (tx == expected[i]) begin
                $display("bit %0d ok: tx = %b", i, tx);
            end else begin
                $fatal(1, "FAIL at bit %0d: tx = %b, expected %b", i, tx, expected[i]);
            end

            repeat (4) @(posedge clk);
        end

        if (busy) begin
            $fatal(1, "FAIL: busy still 1 after the stop bit");
        end else begin
            $display("PASS: uart_tx sent 0x41 correctly");
            $finish;
        end
    end

    initial begin
        #1000 $fatal(1, "FAIL: timeout.");
    end
endmodule

// Self-checking testbench for riscv-tests
// Runs one test program on the core and reads the result from gp (x3) when the CPU halts on EBREAK:
// gp = 1 means PASS, any other value means FAIL in test number gp >> 1 (see riscv_test.h)

`timescale 1ns/1ps
`default_nettype none

module riscv_tb;
    reg clk = 0;
    reg resetn = 0;
    test_soc dut (
        .clk(clk),
        .resetn(resetn)
    );
    always #1 clk = ~clk;

    initial begin
        #20 resetn = 1;
        // The core halts in EXECUTE (state 3) on EBREAK/ECALL
        wait (dut.cpu.state == 3 && dut.cpu.isSYSTEM);
        #10;
        if (dut.cpu.RegisterBank[3] == 1) begin
            $display("PASS");
        end else begin
            $fatal(1, "FAIL: test %0d", dut.cpu.RegisterBank[3] >> 1);
        end
        $finish;
    end

    // Timeout: the CPU never reached EBREAK (e.g. a wrong jump made it loop forever)
    initial begin
        #2000000;
        $fatal(1, "FAIL: timeout, the CPU never reached EBREAK");
    end
endmodule

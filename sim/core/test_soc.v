// Test SoC for developing the core: 8 KB RAM, loaded with a test program chosen at run time

`timescale 1ns/1ps
`default_nettype none

module test_soc (
    input wire clk,
    input wire resetn
);
    // CPU bus signals
    wire mem_valid;
    wire mem_instr;
    reg mem_ready = 0;
    wire [31:0] mem_addr;
    wire [31:0] mem_wdata;
    wire [3:0] mem_wstrb;
    reg [31:0] mem_rdata;

    // RAM: 2048 words, loaded with the test program given by +hex=<file>
    reg [31:0] ram [0:2047];
    reg [1023:0] hexfile;
    initial begin
        if (!$value$plusargs("hex=%s", hexfile)) begin
            $fatal(1, "usage: vvp build/tests/core_tb.out +hex=<file>");
        end
        $readmemh(hexfile, ram);
    end

    // The CPU under development
    core #(.PROGADDR_RESET(32'h0)) cpu (
        .clk(clk),
        .resetn(resetn),
        .mem_valid(mem_valid),
        .mem_instr(mem_instr),
        .mem_ready(mem_ready),
        .mem_addr(mem_addr),
        .mem_wdata(mem_wdata),
        .mem_wstrb(mem_wstrb),
        .mem_rdata(mem_rdata)
    );

    always @(posedge clk) begin
        // Ready: answer each request once, one tick later
        mem_ready <= mem_valid && !mem_ready;

        // Read
        mem_rdata <= ram[mem_addr[12:2]];

        // Write: only the bytes selected by mem_wstrb, once per request
        if (mem_valid && !mem_ready) begin
            if (mem_wstrb[0]) ram[mem_addr[12:2]][7:0] <= mem_wdata[7:0];
            if (mem_wstrb[1]) ram[mem_addr[12:2]][15:8] <= mem_wdata[15:8];
            if (mem_wstrb[2]) ram[mem_addr[12:2]][23:16] <= mem_wdata[23:16];
            if (mem_wstrb[3]) ram[mem_addr[12:2]][31:24] <= mem_wdata[31:24];
        end
    end
    
endmodule
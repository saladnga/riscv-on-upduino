// Sends one byte as a UART frame (start, 8 data bits LSB first, stop), CLKS_PER_BIT ticks per bit

`timescale 1ns/1ps
`default_nettype none

module uart_tx #(
    parameter CLKS_PER_BIT = 104
) (
    input wire clk,
    input wire start,
    input wire [7:0] data,
    output wire tx,
    output reg busy = 0
);
    reg [6:0] clk_count = 0;
    reg [3:0] bit_index = 0;
    reg [9:0] shift = 10'b1111111111;

    assign tx = shift[0];
    always @(posedge clk) begin
        if (~busy && start) begin
            shift <= {1'b1, data, 1'b0};
            busy <= 1;
            clk_count <= 0;
            bit_index <= 0;
        end else if (busy && clk_count < CLKS_PER_BIT - 1) begin
            clk_count <= clk_count + 1;
        end else if (busy && clk_count == CLKS_PER_BIT - 1) begin
            clk_count <= 0;
            shift <= {1'b1, shift[9:1]};
            if (bit_index == 9) begin
                busy <= 0;
            end else begin
                bit_index <= bit_index + 1;
            end
        end
    end
endmodule

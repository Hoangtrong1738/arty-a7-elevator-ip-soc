`timescale 1ns / 1ps

module tick_gen #(
    parameter integer CLK_FREQ_HZ = 100_000_000,
    parameter integer TICK_HZ     = 10
)(
    input  wire clk,
    input  wire rst_n,
    output reg  tick_en
);
    localparam integer MAX_CNT = (CLK_FREQ_HZ / TICK_HZ) - 1;
    reg [26:0] cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt     <= 27'd0;
            tick_en <= 1'b0;
        end else if (cnt == MAX_CNT) begin
            cnt     <= 27'd0;
            tick_en <= 1'b1;
        end else begin
            cnt     <= cnt + 27'd1;
            tick_en <= 1'b0;
        end
    end
endmodule
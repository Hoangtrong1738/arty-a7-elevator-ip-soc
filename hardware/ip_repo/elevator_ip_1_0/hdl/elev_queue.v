`timescale 1ns / 1ps

module elev_queue (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       soft_rst,

    // Lenh goi moi vao (xung hoac muc)
    input  wire [3:0] cab_req_set,
    input  wire [3:0] hall_up_set,
    input  wire [3:0] hall_down_set,

    // Thong tin tu FSM & Cua de xoa dung lenh da phuc vu
    input  wire [1:0] cur_floor,
    input  wire [1:0] direction,     // 0:IDLE, 1:UP, 2:DOWN
    input  wire       door_serving,  // 1 khi cua dang OPENING hoac OPEN

    output reg  [3:0] cab_req_q,
    output reg  [3:0] hall_up_q,
    output reg  [3:0] hall_down_q,
    output wire [3:0] any_req_at
);

    // Tang 4 (bit 3) khong co nut LEN; Tang 1 (bit 0) khong co nut XUONG
    wire [3:0] up_masked   = {1'b0, hall_up_set[2:0]};
    wire [3:0] down_masked = {hall_down_set[3:1], 1'b0};
    wire [3:0] floor_mask  = (4'b0001 << cur_floor);

    // Chi xoa lenh cua tang hien tai khi cua dang mo dung chieu phuc vu
    wire [3:0] clr_cab = door_serving                        ? floor_mask : 4'b0000;
    wire [3:0] clr_up  = (door_serving && direction == 2'd1) ? floor_mask : 4'b0000;
    wire [3:0] clr_dn  = (door_serving && direction == 2'd2) ? floor_mask : 4'b0000;

    assign any_req_at = cab_req_q | hall_up_q | hall_down_q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || soft_rst) begin
            cab_req_q   <= 4'b0000;
            hall_up_q   <= 4'b0000;
            hall_down_q <= 4'b0000;
        end else begin
            cab_req_q   <= (cab_req_q   | cab_req_set) & ~clr_cab;
            hall_up_q   <= (hall_up_q   | up_masked)   & ~clr_up;
            hall_down_q <= (hall_down_q | down_masked) & ~clr_dn;
        end
    end

endmodule
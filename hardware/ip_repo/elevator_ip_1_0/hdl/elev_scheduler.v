`timescale 1ns / 1ps

module elev_scheduler (
    input  wire [1:0] cur_floor,
    input  wire [3:0] cab_req_q,
    input  wire [3:0] hall_up_q,
    input  wire [3:0] hall_down_q,
    input  wire [3:0] any_req_at,

    output reg        req_above,
    output reg        req_below,
    output wire       idle_choose_up,

    output wire [1:0] next_floor_up,
    output wire [1:0] next_floor_dn,
    output reg        req_above_next_up,
    output reg        req_below_next_dn,
    output wire       stop_on_up,
    output wire       stop_on_dn
);

    // 1. Kiem tra phia tren / phia duoi cur_floor con lenh nao khong
    always @(*) begin
        case (cur_floor)
            2'd0:    begin req_above = |any_req_at[3:1]; req_below = 1'b0; end
            2'd1:    begin req_above = |any_req_at[3:2]; req_below = any_req_at[0]; end
            2'd2:    begin req_above = any_req_at[3];    req_below = |any_req_at[1:0]; end
            default: begin req_above = 1'b0;             req_below = |any_req_at[2:0]; end
        endcase
    end

    // 2. Khi thang dang IDLE: chon huong toi tang co lenh gan nhat
    reg [2:0] dist_up, dist_dn;
    always @(*) begin
        dist_up = 3'd7;
        dist_dn = 3'd7;
        case (cur_floor)
            2'd0: begin
                if      (any_req_at[1]) dist_up = 3'd1;
                else if (any_req_at[2]) dist_up = 3'd2;
                else if (any_req_at[3]) dist_up = 3'd3;
            end
            2'd1: begin
                if      (any_req_at[2]) dist_up = 3'd1;
                else if (any_req_at[3]) dist_up = 3'd2;
                if      (any_req_at[0]) dist_dn = 3'd1;
            end
            2'd2: begin
                if      (any_req_at[3]) dist_up = 3'd1;
                if      (any_req_at[1]) dist_dn = 3'd1;
                else if (any_req_at[0]) dist_dn = 3'd2;
            end
            default: begin
                if      (any_req_at[2]) dist_dn = 3'd1;
                else if (any_req_at[1]) dist_dn = 3'd2;
                else if (any_req_at[0]) dist_dn = 3'd3;
            end
        endcase
    end
    assign idle_choose_up = (dist_up <= dist_dn);

    // 3. Quyet dinh dung hay chay luot qua khi cham tang ke tiep
    assign next_floor_up = (cur_floor < 2'd3) ? (cur_floor + 2'd1) : 2'd3;
    assign next_floor_dn = (cur_floor > 2'd0) ? (cur_floor - 2'd1) : 2'd0;

    always @(*) begin
        case (next_floor_up)
            2'd0:    req_above_next_up = |any_req_at[3:1];
            2'd1:    req_above_next_up = |any_req_at[3:2];
            2'd2:    req_above_next_up = any_req_at[3];
            default: req_above_next_up = 1'b0;
        endcase
        case (next_floor_dn)
            2'd0:    req_below_next_dn = 1'b0;
            2'd1:    req_below_next_dn = any_req_at[0];
            2'd2:    req_below_next_dn = |any_req_at[1:0];
            default: req_below_next_dn = |any_req_at[2:0];
        endcase
    end

    // Dang di LEN: dung neu co lenh cabin, lenh hanh lang LEN, hoac lenh XUONG o dinh cao nhat
    assign stop_on_up = cab_req_q[next_floor_up] | hall_up_q[next_floor_up] |
                        (hall_down_q[next_floor_up] & ~req_above_next_up);

    // Dang di XUONG: doi xung
    assign stop_on_dn = cab_req_q[next_floor_dn] | hall_down_q[next_floor_dn] |
                        (hall_up_q[next_floor_dn] & ~req_below_next_dn);

endmodule
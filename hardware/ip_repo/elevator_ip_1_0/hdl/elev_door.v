`timescale 1ns / 1ps

module elev_door #(
    parameter integer DEFAULT_DOOR_MOVE_TICKS = 4,
    parameter integer DEFAULT_DOOR_HOLD_TICKS = 6
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire        tick_en,
    input  wire        enable,
    input  wire        soft_rst,
    input  wire        emergency_stop,

    input  wire        door_start,        // Xung 1 clock tu FSM chinh de mo cua
    input  wire        door_open_btn,
    input  wire        door_close_btn,
    input  wire        obstruction,       // Vat can cua
    input  wire        overload,          // Qua tai
    input  wire        same_floor_reopen, // Goi lai dung tang dang dung

    input  wire [15:0] cfg_door_move_ticks,
    input  wire [15:0] cfg_door_hold_ticks,

    output reg  [1:0]  door_state,        // 0:CLOSED, 1:OPENING, 2:OPEN, 3:CLOSING
    output wire        door_serving,      // 1 khi cua dang OPENING hoac OPEN
    output reg         door_done,         // Xung 1 clock bao cho FSM da dong kin
    output wire        door_blocked
);

    localparam [1:0] DOOR_CLOSED  = 2'd0,
                     DOOR_OPENING = 2'd1,
                     DOOR_OPEN    = 2'd2,
                     DOOR_CLOSING = 2'd3;

    reg [15:0] timer_cnt;

    wire [15:0] eff_dmov = (cfg_door_move_ticks != 16'd0) ? cfg_door_move_ticks : DEFAULT_DOOR_MOVE_TICKS[15:0];
    wire [15:0] eff_dhld = (cfg_door_hold_ticks != 16'd0) ? cfg_door_hold_ticks : DEFAULT_DOOR_HOLD_TICKS[15:0];
    wire [15:0] dmov_val = (eff_dmov > 16'd1) ? (eff_dmov - 16'd1) : 16'd0;
    wire [15:0] dhld_val = (eff_dhld > 16'd1) ? (eff_dhld - 16'd1) : 16'd0;

    wire hold_req = door_open_btn | obstruction | overload;

    assign door_serving = (door_state == DOOR_OPENING) || (door_state == DOOR_OPEN);
    assign door_blocked = obstruction | overload;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || soft_rst) begin
            door_state <= DOOR_CLOSED;
            timer_cnt  <= 16'd0;
            door_done  <= 1'b0;
        end else begin
            door_done <= 1'b0;

            if (emergency_stop) begin
                if (door_state == DOOR_CLOSING)
                    door_state <= DOOR_OPEN; // An toan: khong kep cua luc khan cap
            end else if (enable) begin
                case (door_state)
                    DOOR_CLOSED: begin
                        if (door_start) begin
                            door_state <= DOOR_OPENING;
                            timer_cnt  <= dmov_val;
                        end
                    end

                    DOOR_OPENING: begin
                        if (tick_en) begin
                            if (timer_cnt != 16'd0) timer_cnt <= timer_cnt - 16'd1;
                            else begin
                                door_state <= DOOR_OPEN;
                                timer_cnt  <= dhld_val;
                            end
                        end
                    end

                    DOOR_OPEN: begin
                        if (hold_req) begin
                            timer_cnt <= dhld_val; // Reset bo dem -> giu cua mo mai
                        end else if (door_close_btn) begin
                            door_state <= DOOR_CLOSING; // Dong som neu an toan
                            timer_cnt  <= dmov_val;
                        end else if (tick_en) begin
                            if (timer_cnt != 16'd0) timer_cnt <= timer_cnt - 16'd1;
                            else begin
                                door_state <= DOOR_CLOSING;
                                timer_cnt  <= dmov_val;
                            end
                        end
                    end

                    DOOR_CLOSING: begin
                        if (hold_req || same_floor_reopen) begin
                            door_state <= DOOR_OPENING; // Mo nguoc lai ngay
                            timer_cnt  <= dmov_val;
                        end else if (tick_en) begin
                            if (timer_cnt != 16'd0) timer_cnt <= timer_cnt - 16'd1;
                            else begin
                                door_state <= DOOR_CLOSED;
                                door_done  <= 1'b1; // Bao xong cho FSM chinh
                            end
                        end
                    end
                endcase
            end
        end
    end

endmodule
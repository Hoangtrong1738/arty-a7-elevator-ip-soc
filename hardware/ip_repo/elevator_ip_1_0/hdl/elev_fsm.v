`timescale 1ns / 1ps

module elev_fsm #(
    parameter integer DEFAULT_MOVE_TICKS = 10
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire        tick_en,
    input  wire        enable,
    input  wire        soft_rst,
    input  wire        emergency_stop,
    input  wire [15:0] cfg_move_ticks,

    input  wire [3:0]  hall_up_q,
    input  wire [3:0]  hall_down_q,
    input  wire [3:0]  any_req_at,
    input  wire        req_above,
    input  wire        req_below,
    input  wire        idle_choose_up,
    input  wire [1:0]  next_floor_up,
    input  wire [1:0]  next_floor_dn,
    input  wire        req_above_next_up,
    input  wire        req_below_next_dn,
    input  wire        stop_on_up,
    input  wire        stop_on_dn,

    input  wire [1:0]  door_state,
    input  wire        door_done,

    output reg  [1:0]  cur_floor,     // 0..3 -> Tang 1..4
    output reg  [2:0]  fsm_state,     // 0:IDLE, 1:MOVE_UP, 2:MOVE_DN, 3:DOOR, 4:EMERG
    output reg  [1:0]  direction,     // 0:IDLE, 1:UP, 2:DOWN
    output reg         door_start,
    output wire        moving,
    output reg         arrived_pulse
);

    localparam [2:0] ST_IDLE    = 3'd0,
                     ST_MOVE_UP = 3'd1,
                     ST_MOVE_DN = 3'd2,
                     ST_DOOR    = 3'd3,
                     ST_EMERG   = 3'd4;

    localparam [1:0] DIR_IDLE = 2'd0,
                     DIR_UP   = 2'd1,
                     DIR_DOWN = 2'd2;

    reg [15:0] timer_cnt;
    wire [15:0] eff_move = (cfg_move_ticks != 16'd0) ? cfg_move_ticks : DEFAULT_MOVE_TICKS[15:0];
    wire [15:0] move_val = (eff_move > 16'd1) ? (eff_move - 16'd1) : 16'd0;

    assign moving = (fsm_state == ST_MOVE_UP) || (fsm_state == ST_MOVE_DN);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || soft_rst) begin
            cur_floor     <= 2'd0;
            fsm_state     <= ST_IDLE;
            direction     <= DIR_IDLE;
            timer_cnt     <= 16'd0;
            door_start    <= 1'b0;
            arrived_pulse <= 1'b0;
        end else begin
            door_start    <= 1'b0;
            arrived_pulse <= 1'b0;

            if (emergency_stop) begin
                fsm_state <= ST_EMERG;
                direction <= DIR_IDLE;
                timer_cnt <= 16'd0;
            end else if (enable) begin
                case (fsm_state)
                    ST_IDLE: begin
                        direction <= DIR_IDLE;
                        if (any_req_at[cur_floor]) begin
                            fsm_state     <= ST_DOOR;
                            door_start    <= 1'b1;
                            arrived_pulse <= 1'b1;
                            if (hall_up_q[cur_floor])         direction <= DIR_UP;
                            else if (hall_down_q[cur_floor])  direction <= DIR_DOWN;
                            else if (req_above && !req_below) direction <= DIR_UP;
                            else if (req_below && !req_above) direction <= DIR_DOWN;
                            else if (req_above && req_below)  direction <= idle_choose_up ? DIR_UP : DIR_DOWN;
                        end else if (req_above || req_below) begin
                            if (idle_choose_up && req_above) begin
                                direction <= DIR_UP;
                                fsm_state <= ST_MOVE_UP;
                                timer_cnt <= move_val;
                            end else if (req_below) begin
                                direction <= DIR_DOWN;
                                fsm_state <= ST_MOVE_DN;
                                timer_cnt <= move_val;
                            end else begin
                                direction <= DIR_UP;
                                fsm_state <= ST_MOVE_UP;
                                timer_cnt <= move_val;
                            end
                        end
                    end

                    ST_MOVE_UP: begin
                        direction <= DIR_UP;
                        if (tick_en) begin
                            if (timer_cnt != 16'd0) begin
                                timer_cnt <= timer_cnt - 16'd1;
                            end else begin
                                cur_floor <= next_floor_up;
                                if (stop_on_up) begin
                                    fsm_state     <= ST_DOOR;
                                    door_start    <= 1'b1;
                                    arrived_pulse <= 1'b1;
                                    if (!hall_up_q[next_floor_up] && !req_above_next_up && hall_down_q[next_floor_up])
                                        direction <= DIR_DOWN;
                                end else if (req_above_next_up) begin
                                    timer_cnt <= move_val;
                                end else begin
                                    fsm_state <= ST_IDLE;
                                    direction <= DIR_IDLE;
                                end
                            end
                        end
                    end

                    ST_MOVE_DN: begin
                        direction <= DIR_DOWN;
                        if (tick_en) begin
                            if (timer_cnt != 16'd0) begin
                                timer_cnt <= timer_cnt - 16'd1;
                            end else begin
                                cur_floor <= next_floor_dn;
                                if (stop_on_dn) begin
                                    fsm_state     <= ST_DOOR;
                                    door_start    <= 1'b1;
                                    arrived_pulse <= 1'b1;
                                    if (!hall_down_q[next_floor_dn] && !req_below_next_dn && hall_up_q[next_floor_dn])
                                        direction <= DIR_UP;
                                end else if (req_below_next_dn) begin
                                    timer_cnt <= move_val;
                                end else begin
                                    fsm_state <= ST_IDLE;
                                    direction <= DIR_IDLE;
                                end
                            end
                        end
                    end

                    ST_DOOR: begin
                        if (door_done) begin
                            if (direction == DIR_UP) begin
                                if (req_above) begin
                                    fsm_state <= ST_MOVE_UP;
                                    timer_cnt <= move_val;
                                end else if (hall_down_q[cur_floor]) begin
                                    direction     <= DIR_DOWN;
                                    door_start    <= 1'b1;
                                    arrived_pulse <= 1'b1;
                                end else if (req_below) begin
                                    direction <= DIR_DOWN;
                                    fsm_state <= ST_MOVE_DN;
                                    timer_cnt <= move_val;
                                end else begin
                                    direction <= DIR_IDLE;
                                    fsm_state <= ST_IDLE;
                                end
                            end else if (direction == DIR_DOWN) begin
                                if (req_below) begin
                                    fsm_state <= ST_MOVE_DN;
                                    timer_cnt <= move_val;
                                end else if (hall_up_q[cur_floor]) begin
                                    direction     <= DIR_UP;
                                    door_start    <= 1'b1;
                                    arrived_pulse <= 1'b1;
                                end else if (req_above) begin
                                    direction <= DIR_UP;
                                    fsm_state <= ST_MOVE_UP;
                                    timer_cnt <= move_val;
                                end else begin
                                    direction <= DIR_IDLE;
                                    fsm_state <= ST_IDLE;
                                end
                            end else begin
                                if (any_req_at[cur_floor]) begin
                                    door_start    <= 1'b1;
                                    arrived_pulse <= 1'b1;
                                    if (hall_up_q[cur_floor])        direction <= DIR_UP;
                                    else if (hall_down_q[cur_floor]) direction <= DIR_DOWN;
                                end else if (req_above || req_below) begin
                                    if (idle_choose_up && req_above) begin
                                        direction <= DIR_UP;
                                        fsm_state <= ST_MOVE_UP;
                                        timer_cnt <= move_val;
                                    end else if (req_below) begin
                                        direction <= DIR_DOWN;
                                        fsm_state <= ST_MOVE_DN;
                                        timer_cnt <= move_val;
                                    end else begin
                                        direction <= DIR_UP;
                                        fsm_state <= ST_MOVE_UP;
                                        timer_cnt <= move_val;
                                    end
                                end else begin
                                    direction <= DIR_IDLE;
                                    fsm_state <= ST_IDLE;
                                end
                            end
                        end
                    end

                    ST_EMERG: begin
                        fsm_state <= (door_state != 2'd0) ? ST_DOOR : ST_IDLE;
                    end

                    default: fsm_state <= ST_IDLE;
                endcase
            end
        end
    end

endmodule
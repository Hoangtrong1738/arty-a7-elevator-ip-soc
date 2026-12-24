`timescale 1ns / 1ps

module elevator_core #(
    parameter integer DEFAULT_MOVE_TICKS      = 10,
    parameter integer DEFAULT_DOOR_MOVE_TICKS = 4,
    parameter integer DEFAULT_DOOR_HOLD_TICKS = 6
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire        tick_en,

    input  wire        enable,
    input  wire        soft_rst,
    input  wire        emergency_stop,
    input  wire        door_open_btn,
    input  wire        door_close_btn,
    input  wire        obstruction,
    input  wire        overload,

    input  wire [3:0]  cab_req_set,
    input  wire [3:0]  hall_up_set,
    input  wire [3:0]  hall_down_set,

    input  wire [15:0] cfg_move_ticks,
    input  wire [15:0] cfg_door_move_ticks,
    input  wire [15:0] cfg_door_hold_ticks,

    output wire [1:0]  cur_floor,
    output wire [2:0]  fsm_state,
    output wire [1:0]  direction,
    output wire [1:0]  door_state,
    output wire        moving,
    output wire        door_blocked,
    output wire        arrived_pulse,

    output wire [3:0]  cab_req_q,
    output wire [3:0]  hall_up_q,
    output wire [3:0]  hall_down_q
);

    wire [3:0] any_req_at;
    wire       req_above, req_below, idle_choose_up;
    wire [1:0] next_floor_up, next_floor_dn;
    wire       req_above_next_up, req_below_next_dn;
    wire       stop_on_up, stop_on_dn;
    wire       door_start, door_serving, door_done;

    wire same_floor_reopen = cab_req_q[cur_floor] |
                             ((direction == 2'd1) && hall_up_q[cur_floor]) |
                             ((direction == 2'd2) && hall_down_q[cur_floor]);

    elev_queue u_queue (
        .clk           (clk),
        .rst_n         (rst_n),
        .soft_rst      (soft_rst),
        .cab_req_set   (cab_req_set),
        .hall_up_set   (hall_up_set),
        .hall_down_set (hall_down_set),
        .cur_floor     (cur_floor),
        .direction     (direction),
        .door_serving  (door_serving),
        .cab_req_q     (cab_req_q),
        .hall_up_q     (hall_up_q),
        .hall_down_q   (hall_down_q),
        .any_req_at    (any_req_at)
    );

    elev_scheduler u_scheduler (
        .cur_floor         (cur_floor),
        .cab_req_q         (cab_req_q),
        .hall_up_q         (hall_up_q),
        .hall_down_q       (hall_down_q),
        .any_req_at        (any_req_at),
        .req_above         (req_above),
        .req_below         (req_below),
        .idle_choose_up    (idle_choose_up),
        .next_floor_up     (next_floor_up),
        .next_floor_dn     (next_floor_dn),
        .req_above_next_up (req_above_next_up),
        .req_below_next_dn (req_below_next_dn),
        .stop_on_up        (stop_on_up),
        .stop_on_dn        (stop_on_dn)
    );

    elev_door #(
        .DEFAULT_DOOR_MOVE_TICKS (DEFAULT_DOOR_MOVE_TICKS),
        .DEFAULT_DOOR_HOLD_TICKS (DEFAULT_DOOR_HOLD_TICKS)
    ) u_door (
        .clk                 (clk),
        .rst_n               (rst_n),
        .tick_en             (tick_en),
        .enable              (enable),
        .soft_rst            (soft_rst),
        .emergency_stop      (emergency_stop),
        .door_start          (door_start),
        .door_open_btn       (door_open_btn),
        .door_close_btn      (door_close_btn),
        .obstruction         (obstruction),
        .overload            (overload),
        .same_floor_reopen   (same_floor_reopen),
        .cfg_door_move_ticks (cfg_door_move_ticks),
        .cfg_door_hold_ticks (cfg_door_hold_ticks),
        .door_state          (door_state),
        .door_serving        (door_serving),
        .door_done           (door_done),
        .door_blocked        (door_blocked)
    );

    elev_fsm #(
        .DEFAULT_MOVE_TICKS (DEFAULT_MOVE_TICKS)
    ) u_fsm (
        .clk               (clk),
        .rst_n             (rst_n),
        .tick_en           (tick_en),
        .enable            (enable),
        .soft_rst          (soft_rst),
        .emergency_stop    (emergency_stop),
        .cfg_move_ticks    (cfg_move_ticks),
        .hall_up_q         (hall_up_q),
        .hall_down_q       (hall_down_q),
        .any_req_at        (any_req_at),
        .req_above         (req_above),
        .req_below         (req_below),
        .idle_choose_up    (idle_choose_up),
        .next_floor_up     (next_floor_up),
        .next_floor_dn     (next_floor_dn),
        .req_above_next_up (req_above_next_up),
        .req_below_next_dn (req_below_next_dn),
        .stop_on_up        (stop_on_up),
        .stop_on_dn        (stop_on_dn),
        .door_state        (door_state),
        .door_done         (door_done),
        .cur_floor         (cur_floor),
        .fsm_state         (fsm_state),
        .direction         (direction),
        .door_start        (door_start),
        .moving            (moving),
        .arrived_pulse     (arrived_pulse)
    );

endmodule
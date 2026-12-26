`timescale 1ns / 1ps

module tb_elevator_core;

    localparam CLK_PERIOD = 10; // 100 MHz

    localparam [2:0] ST_IDLE = 3'd0, ST_MOVE_UP = 3'd1, ST_MOVE_DN = 3'd2,
                     ST_DOOR = 3'd3, ST_EMERG   = 3'd4;
    localparam [1:0] DOOR_CLOSED = 2'd0, DOOR_OPENING = 2'd1,
                     DOOR_OPEN   = 2'd2, DOOR_CLOSING = 2'd3;

    reg        clk, rst_n, tick_en;
    reg        enable, soft_rst, emergency_stop;
    reg        door_open_btn, door_close_btn, obstruction, overload;
    reg  [3:0] cab_req_set, hall_up_set, hall_down_set;

    wire [1:0] cur_floor, direction, door_state;
    wire [2:0] fsm_state;
    wire       moving, door_blocked, arrived_pulse;
    wire [3:0] cab_req_q, hall_up_q, hall_down_q;

    // Chuoi ASCII giup doc truc quan tren XSIM (chuot phai -> Radix -> ASCII)
    reg [8*8-1:0] fsm_str, dir_str, door_str;
    always @(*) begin
        case (fsm_state)
            3'd0:    fsm_str = "IDLE    ";
            3'd1:    fsm_str = "MOVE_UP ";
            3'd2:    fsm_str = "MOVE_DN ";
            3'd3:    fsm_str = "DOOR    ";
            3'd4:    fsm_str = "EMERG   ";
            default: fsm_str = "UNKNOWN ";
        endcase
        case (direction)
            2'd1:    dir_str = "UP      ";
            2'd2:    dir_str = "DOWN    ";
            default: dir_str = "IDLE    ";
        endcase
        case (door_state)
            2'd0:    door_str = "CLOSED  ";
            2'd1:    door_str = "OPENING ";
            2'd2:    door_str = "OPEN    ";
            default: door_str = "CLOSING ";
        endcase
    end

    integer err_cnt, test_num, wait_cnt;
    reg [1:0] stop_log [0:7];
    integer   stop_idx;

    elevator_core #(
        .DEFAULT_MOVE_TICKS      (8),
        .DEFAULT_DOOR_MOVE_TICKS (6),
        .DEFAULT_DOOR_HOLD_TICKS (8)
    ) dut (
        .clk                 (clk),
        .rst_n               (rst_n),
        .tick_en             (tick_en),
        .enable              (enable),
        .soft_rst            (soft_rst),
        .emergency_stop      (emergency_stop),
        .door_open_btn       (door_open_btn),
        .door_close_btn      (door_close_btn),
        .obstruction         (obstruction),
        .overload            (overload),
        .cab_req_set         (cab_req_set),
        .hall_up_set         (hall_up_set),
        .hall_down_set       (hall_down_set),
        .cfg_move_ticks      (16'd0),
        .cfg_door_move_ticks (16'd0),
        .cfg_door_hold_ticks (16'd0),
        .cur_floor           (cur_floor),
        .fsm_state           (fsm_state),
        .direction           (direction),
        .door_state          (door_state),
        .moving              (moving),
        .door_blocked        (door_blocked),
        .arrived_pulse       (arrived_pulse),
        .cab_req_q           (cab_req_q),
        .hall_up_q           (hall_up_q),
        .hall_down_q         (hall_down_q)
    );

    initial clk = 1'b0;
    always #(CLK_PERIOD/2) clk = ~clk;

    always @(posedge clk) begin
        if (rst_n && arrived_pulse && stop_idx < 8) begin
            stop_log[stop_idx] <= cur_floor;
            stop_idx <= stop_idx + 1;
        end
    end

    task press_call;
        input [3:0] cab, up, down;
        begin
            @(posedge clk);
            cab_req_set   <= cab;
            hall_up_set   <= up;
            hall_down_set <= down;
            @(posedge clk);
            cab_req_set   <= 4'b0000;
            hall_up_set   <= 4'b0000;
            hall_down_set <= 4'b0000;
        end
    endtask

    task wait_idle;
        input integer max_cyc;
        integer c;
        begin
            c = 0;
            while (fsm_state != ST_IDLE && c < max_cyc) begin
                @(posedge clk);
                c = c + 1;
            end
            if (c >= max_cyc) begin
                $display("[FAIL] Test %0d: Timeout cho ST_IDLE", test_num);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    task check_eq;
        input [31:0] actual, expected;
        input [8*64-1:0] msg;
        begin
            if (actual !== expected) begin
                $display("[FAIL] Test %0d: %0s | thuc te=%0d, ky vong=%0d @ %0t",
                         test_num, msg, actual, expected, $time);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    initial begin
        err_cnt = 0; test_num = 0; stop_idx = 0;
        rst_n = 0; tick_en = 1; enable = 1; soft_rst = 0;
        emergency_stop = 0; door_open_btn = 0; door_close_btn = 0;
        obstruction = 0; overload = 0;
        cab_req_set = 0; hall_up_set = 0; hall_down_set = 0;

        repeat (5) @(posedge clk);
        rst_n = 1;
        repeat (2) @(posedge clk);

        // TEST 1: Tang 1 -> Tang 3
        test_num = 1; stop_idx = 0;
        press_call(4'b0100, 4'b0000, 4'b0000);
        repeat (2) @(posedge clk);
        check_eq(fsm_state, ST_MOVE_UP, "Phai bat dau di len");
        wait_idle(150);
        check_eq(cur_floor, 2'd2, "Phai dung tai Tang 3 (index 2)");
        check_eq(stop_idx, 1, "Chi dung 1 lan");
        $display("[PASS] Test 1: Goi don le F1 -> F3");

        // TEST 2: SCAN/LOOK (Tu F3: Cab F1, Hall_Up F2, Hall_Down F4 -> F4 -> F1 -> F2)
        test_num = 2; stop_idx = 0;
        press_call(4'b0001, 4'b0010, 4'b1000);
        repeat (2) @(posedge clk);
        wait_idle(400);
        check_eq(stop_idx, 3, "SCAN phai dung du 3 lan");
        check_eq(stop_log[0], 2'd3, "Dung lan 1: Tang 4");
        check_eq(stop_log[1], 2'd0, "Dung lan 2: Tang 1");
        check_eq(stop_log[2], 2'd1, "Dung lan 3: Tang 2");
        $display("[PASS] Test 2: Thuat toan SCAN (F3 -> F4 -> F1 -> F2)");

        // TEST 3: Vat can mo nguoc cua & Qua tai khoa dong cua
        test_num = 3;
        press_call(4'b0010, 4'b0000, 4'b0000);
        wait_cnt = 0;
        while (door_state != DOOR_CLOSING && wait_cnt < 60) begin @(posedge clk); wait_cnt = wait_cnt + 1; end
        obstruction = 1'b1;
        repeat (2) @(posedge clk);
        check_eq(door_state, DOOR_OPENING, "Gap vat can phai mo nguoc cua");

        while (door_state != DOOR_OPEN && wait_cnt < 100) begin @(posedge clk); wait_cnt = wait_cnt + 1; end
        obstruction = 1'b0; overload = 1'b1; door_close_btn = 1'b1;
        repeat (12) begin
            @(posedge clk);
            check_eq(door_state, DOOR_OPEN, "Qua tai khong duoc dong cua");
        end
        overload = 1'b0;
        repeat (2) @(posedge clk);
        check_eq(door_state, DOOR_CLOSING, "Het qua tai phai dong cua ngay");
        door_close_btn = 1'b0;
        wait_idle(40);
        $display("[PASS] Test 3: Vat can & Qua tai");

        // TEST 4: Che nut tang bien
        test_num = 4;
        press_call(4'b0000, 4'b1000, 4'b0001);
        repeat (3) @(posedge clk);
        check_eq(cab_req_q | hall_up_q | hall_down_q, 4'd0, "Nut bien phai bi bo qua");
        $display("[PASS] Test 4: Che nut tang bien");

        // TEST 5: Dung khan cap & tiep tuc
        test_num = 5;
        press_call(4'b1000, 4'b0000, 4'b0000);
        repeat (4) @(posedge clk);
        emergency_stop = 1'b1;
        repeat (2) @(posedge clk);
        check_eq(fsm_state, ST_EMERG, "Phai vao ST_EMERG");
        check_eq(moving, 1'b0, "Phai dung cabin");
        emergency_stop = 1'b0;
        repeat (3) @(posedge clk);
        wait_idle(150);
        check_eq(cur_floor, 2'd3, "Het khan cap phai toi Tang 4");
        $display("[PASS] Test 5: Dung khan cap & khoi phuc");

        // TEST 6: Soft reset
        test_num = 6;
        soft_rst = 1'b1;
        @(posedge clk);
        soft_rst = 1'b0;
        repeat (2) @(posedge clk);
        check_eq(cur_floor, 2'd0, "Soft reset ve Tang 1");
        check_eq(fsm_state, ST_IDLE, "Soft reset ve IDLE");
        $display("[PASS] Test 6: Soft reset");

        if (err_cnt == 0) $display("=== ALL 6 TESTS PASSED (0 ERRORS) ===");
        else              $display("=== FAILED WITH %0d ERRORS ===", err_cnt);
        $finish;
    end

endmodule
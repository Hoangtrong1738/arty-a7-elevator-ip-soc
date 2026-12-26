`timescale 1ns / 1ps

module tb_elev_door;

    reg        clk, rst_n, tick_en, enable, soft_rst, emergency_stop;
    reg        door_start, door_open_btn, door_close_btn;
    reg        obstruction, overload, same_floor_reopen;

    wire [1:0] door_state;
    wire       door_serving, door_done, door_blocked;

    reg  [8*8-1:0] door_str;
    integer err_cnt, test_num;

    always @(*) begin
        case (door_state)
            2'd0:    door_str = "CLOSED  ";
            2'd1:    door_str = "OPENING ";
            2'd2:    door_str = "OPEN    ";
            default: door_str = "CLOSING ";
        endcase
    end

    elev_door #(
        .DEFAULT_DOOR_MOVE_TICKS (4),
        .DEFAULT_DOOR_HOLD_TICKS (6)
    ) dut (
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
        .cfg_door_move_ticks (16'd0),
        .cfg_door_hold_ticks (16'd0),
        .door_state          (door_state),
        .door_serving        (door_serving),
        .door_done           (door_done),
        .door_blocked        (door_blocked)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    task pulse_start;
        begin
            @(posedge clk); door_start <= 1'b1;
            @(posedge clk); door_start <= 1'b0;
        end
    endtask

    task check_st;
        input [1:0] exp_st;
        input [8*48-1:0] msg;
        begin
            if (door_state !== exp_st) begin
                $display("[FAIL] Test %0d (%0s): got=%0d exp=%0d @ %0t",
                         test_num, msg, door_state, exp_st, $time);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    initial begin
        err_cnt = 0; test_num = 0;
        rst_n = 0; tick_en = 1; enable = 1; soft_rst = 0; emergency_stop = 0;
        door_start = 0; door_open_btn = 0; door_close_btn = 0;
        obstruction = 0; overload = 0; same_floor_reopen = 0;

        repeat (3) @(posedge clk);
        rst_n = 1;
        @(posedge clk);

        // Test 1: Chu trinh 4 pha binh thuong (CLOSED -> OPENING -> OPEN -> CLOSING -> CLOSED + door_done)
        test_num = 1;
        pulse_start();
        repeat (1) @(posedge clk); check_st(2'd1, "Enter OPENING");
        repeat (4) @(posedge clk); check_st(2'd2, "Enter OPEN");
        repeat (6) @(posedge clk); check_st(2'd3, "Enter CLOSING");
        repeat (4) @(posedge clk); check_st(2'd0, "Back to CLOSED");

        // Test 2: Vat can khi dang CLOSING -> dao chieu ve OPENING ngay lap tuc
        test_num = 2;
        pulse_start();
        repeat (12) @(posedge clk); // Dang o CLOSING
        check_st(2'd3, "In CLOSING before obstruction");
        @(posedge clk); obstruction <= 1'b1;
        repeat (2) @(posedge clk);
        check_st(2'd1, "Reopen on obstruction");
        @(posedge clk); obstruction <= 1'b0;

        // Test 3: Qua tai trong pha OPEN -> khoa cung OPEN du bam door_close_btn
        test_num = 3;
        repeat (4) @(posedge clk); // Vao OPEN
        @(posedge clk); overload <= 1'b1; door_close_btn <= 1'b1;
        repeat (8) @(posedge clk);
        check_st(2'd2, "Locked OPEN on overload");
        @(posedge clk); overload <= 1'b0; door_close_btn <= 1'b1;
        repeat (2) @(posedge clk);
        check_st(2'd3, "Fast close after overload cleared");
        @(posedge clk); door_close_btn <= 1'b0;

        // Test 4: Dung khan cap khi dang CLOSING -> mo ra OPEN de tranh kep
        test_num = 4;
        @(posedge clk); emergency_stop <= 1'b1;
        repeat (2) @(posedge clk);
        check_st(2'd2, "Open on emergency during CLOSING");
        @(posedge clk); emergency_stop <= 1'b0;
        repeat (12) @(posedge clk);
        check_st(2'd0, "Finish closing after emergency");

        if (err_cnt == 0) $display("=== tb_elev_door: ALL 4 TESTS PASSED (0 errors) ===");
        else              $display("=== tb_elev_door: FAILED (%0d errors) ===", err_cnt);
        $finish;
    end

endmodule

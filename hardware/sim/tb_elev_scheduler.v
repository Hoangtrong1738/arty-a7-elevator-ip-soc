`timescale 1ns / 1ps

module tb_elev_scheduler;

    reg  [1:0] cur_floor;
    reg  [3:0] cab_req_q, hall_up_q, hall_down_q;
    wire [3:0] any_req_at = cab_req_q | hall_up_q | hall_down_q;

    wire       req_above, req_below, idle_choose_up;
    wire [1:0] next_floor_up, next_floor_dn;
    wire       req_above_next_up, req_below_next_dn;
    wire       stop_on_up, stop_on_dn;

    integer err_cnt, test_num;

    elev_scheduler dut (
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

    task check_bit;
        input actual, expected;
        input [8*48-1:0] msg;
        begin
            if (actual !== expected) begin
                $display("[FAIL] Test %0d (%0s): got=%b exp=%b", test_num, msg, actual, expected);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    initial begin
        err_cnt = 0; test_num = 0;
        cur_floor = 2'd0; cab_req_q = 0; hall_up_q = 0; hall_down_q = 0;
        #10;

        // Test 1: IDLE tai T2, co yeu cau T1 va T3 (cach deu 1 tang) -> uu tien chieu LEN
        test_num = 1;
        cur_floor = 2'd1; cab_req_q = 4'b0101; hall_up_q = 0; hall_down_q = 0;
        #20;
        check_bit(req_above,      1'b1, "req_above");
        check_bit(req_below,      1'b1, "req_below");
        check_bit(idle_choose_up, 1'b1, "Tie-break UP");

        // Test 2: IDLE tai T3, yeu cau T2 (cach 1) va T4 (cach 1) -> uu tien LEN; T1 (cach 2) vs T4 (cach 1) -> LEN
        test_num = 2;
        cur_floor = 2'd2; cab_req_q = 4'b0001; hall_up_q = 4'b0010; hall_down_q = 4'b1000;
        #20;
        check_bit(idle_choose_up, 1'b1, "T3: T4(1) vs T2(1) -> UP");

        // Test 3: IDLE tai T3, chi co yeu cau T2 (cach 1) va khong co T4 -> chon XUONG
        test_num = 3;
        cur_floor = 2'd2; cab_req_q = 4'b0010; hall_up_q = 0; hall_down_q = 0;
        #20;
        check_bit(req_above,      1'b0, "No req above");
        check_bit(req_below,      1'b1, "Req below");
        check_bit(idle_choose_up, 1'b0, "Choose DOWN");

        // Test 4: LOOK di LEN tu T1 -> T2 chi co hall_down[1], phia tren CON T4 -> KHONG DUNG o T2
        test_num = 4;
        cur_floor = 2'd0; cab_req_q = 4'b1000; hall_up_q = 0; hall_down_q = 4'b0010;
        #20;
        check_bit(req_above_next_up, 1'b1, "Still req above T2");
        check_bit(stop_on_up,        1'b0, "Pass T2 going UP");

        // Test 5: LOOK di LEN tu T1 -> T2 chi co hall_down[1], phia tren TRONG -> DUNG tai T2 de quay dau
        test_num = 5;
        cur_floor = 2'd0; cab_req_q = 4'b0000; hall_up_q = 0; hall_down_q = 4'b0010;
        #20;
        check_bit(req_above_next_up, 1'b0, "No req above T2");
        check_bit(stop_on_up,        1'b1, "LOOK stop at peak T2");

        // Test 6: LOOK di XUONG tu T4 -> T3 chi co hall_up[2], phia duoi TRONG -> DUNG tai T3
        test_num = 6;
        cur_floor = 2'd3; cab_req_q = 4'b0000; hall_up_q = 4'b0100; hall_down_q = 4'b0000;
        #20;
        check_bit(req_below_next_dn, 1'b0, "No req below T3");
        check_bit(stop_on_dn,        1'b1, "LOOK stop at bottom T3");

        #20;
        if (err_cnt == 0) $display("=== tb_elev_scheduler: ALL 6 TESTS PASSED (0 errors) ===");
        else              $display("=== tb_elev_scheduler: FAILED (%0d errors) ===", err_cnt);
        $finish;
    end

endmodule

`timescale 1ns / 1ps

module tb_elev_queue;

    reg        clk, rst_n, soft_rst;
    reg  [3:0] cab_req_set, hall_up_set, hall_down_set;
    reg  [1:0] cur_floor, direction;
    reg        door_serving;

    wire [3:0] cab_req_q, hall_up_q, hall_down_q, any_req_at;

    reg  [8*6-1:0] dir_str;
    integer err_cnt, test_num;

    always @(*) begin
        case (direction)
            2'd1:    dir_str = "UP    ";
            2'd2:    dir_str = "DOWN  ";
            default: dir_str = "IDLE  ";
        endcase
    end

    elev_queue dut (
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

    initial clk = 1'b0;
    always #5 clk = ~clk;

    task check_q;
        input [3:0] exp_cab, exp_up, exp_dn;
        input [8*48-1:0] msg;
        begin
            if (cab_req_q !== exp_cab || hall_up_q !== exp_up || hall_down_q !== exp_dn) begin
                $display("[FAIL] Test %0d (%0s): got cab=%b up=%b dn=%b, exp=%b %b %b",
                         test_num, msg, cab_req_q, hall_up_q, hall_down_q, exp_cab, exp_up, exp_dn);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    initial begin
        err_cnt = 0; test_num = 0;
        rst_n = 0; soft_rst = 0;
        cab_req_set = 0; hall_up_set = 0; hall_down_set = 0;
        cur_floor = 2'd0; direction = 2'd0; door_serving = 0;

        repeat (3) @(posedge clk);
        rst_n = 1;
        @(posedge clk);

        // Test 1: Loc lenh bien bat hop le (len Tang 4 = bit 3, xuong Tang 1 = bit 0)
        test_num = 1;
        @(posedge clk);
        hall_up_set   <= 4'b1000;
        hall_down_set <= 4'b0001;
        @(posedge clk);
        hall_up_set   <= 4'b0000;
        hall_down_set <= 4'b0000;
        @(posedge clk);
        check_q(4'b0000, 4'b0000, 4'b0000, "Boundary filter");

        // Test 2: Chot dong thoi 3 hang doi
        test_num = 2;
        @(posedge clk);
        cab_req_set   <= 4'b0101; // Cabin T1, T3
        hall_up_set   <= 4'b0010; // Sanh len T2
        hall_down_set <= 4'b1010; // Sanh xuong T2, T4
        @(posedge clk);
        cab_req_set   <= 4'b0000;
        hall_up_set   <= 4'b0000;
        hall_down_set <= 4'b0000;
        @(posedge clk);
        check_q(4'b0101, 4'b0010, 4'b1010, "Latch 3 queues");

        // Test 3: Mo cua tai Tang 2 theo chieu LEN -> chi xoa up[1], giu nguyen dn[1]
        test_num = 3;
        @(posedge clk);
        cur_floor    <= 2'd1; // Tang 2
        direction    <= 2'd1; // UP
        door_serving <= 1'b1;
        @(posedge clk);
        door_serving <= 1'b0;
        @(posedge clk);
        check_q(4'b0101, 4'b0000, 4'b1010, "Clear only UP at T2");

        // Test 4: Xoa Tang 3 (cab) dong thoi chot lenh moi Tang 4 (cab) trong cung 1 clock
        test_num = 4;
        @(posedge clk);
        cur_floor    <= 2'd2; // Tang 3
        direction    <= 2'd1;
        door_serving <= 1'b1;
        cab_req_set  <= 4'b1000; // Bam them Tang 4
        @(posedge clk);
        door_serving <= 1'b0;
        cab_req_set  <= 4'b0000;
        @(posedge clk);
        check_q(4'b1001, 4'b0000, 4'b1010, "Clear T3 + Set T4 same clk");

        // Test 5: Soft reset xoa sach toan bo hang doi
        test_num = 5;
        @(posedge clk);
        soft_rst <= 1'b1;
        @(posedge clk);
        soft_rst <= 1'b0;
        @(posedge clk);
        check_q(4'b0000, 4'b0000, 4'b0000, "Soft reset");

        if (err_cnt == 0) $display("=== tb_elev_queue: ALL 5 TESTS PASSED (0 errors) ===");
        else              $display("=== tb_elev_queue: FAILED (%0d errors) ===", err_cnt);
        $finish;
    end

endmodule

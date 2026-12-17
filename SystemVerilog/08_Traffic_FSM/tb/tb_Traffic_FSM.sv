module tb_traffic_fsm;
    localparam int G_TIME = 5;
    localparam int Y_TIME = 2;

    logic clk;
    logic rst_n;
    logic tick;

    logic HG, HY, HR, VG, VY, VR;

    traffic_fsm #(.G_TIME(G_TIME), .Y_TIME(Y_TIME)) dut (.*);

    initial clk = 0;
    always #5 clk = ~clk;

    typedef enum logic [1:0] {HG_VR, HY_VR, HR_VG, HR_VY} state_t;
    state_t exp_state;
    logic [$clog2(G_TIME > Y_TIME ? G_TIME : Y_TIME)-1:0] exp_cnt;
    logic [5:0] exp_light;
    int errors;

    task automatic check();
        if (dut.state !== exp_state) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=state rst_n=%b exp=%b got=%b",
                    $time, rst_n, exp_state, dut.state);
        end
        if (dut.cnt !== exp_cnt) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=cnt rst_n=%b exp=%b got=%b",
                    $time, rst_n, exp_cnt, dut.cnt);
        end
        if ({HG, HY, HR, VG, VY, VR} !== exp_light) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=light rst_n=%b exp=%b got=%b",
                    $time, rst_n, exp_light, {HG, HY, HR, VG, VY, VR});
        end
    endtask

    int limit;

    task automatic step(input logic rst_n_, logic tick_);
        @(negedge clk); rst_n = rst_n_; tick = tick_;
        @(posedge clk); #1;
        if (!rst_n_) begin
            exp_state = HG_VR;
            exp_cnt   = '0;
        end else begin
            if (tick_) begin
                case (exp_state)
                    HG_VR: limit = G_TIME;
                    HY_VR: limit = Y_TIME;
                    HR_VG: limit = G_TIME;
                    HR_VY: limit = Y_TIME;
                endcase
                if (exp_cnt == limit - 1) begin 
                    exp_state = exp_state.next();
                    exp_cnt = 0;
                end else begin
                    exp_cnt = exp_cnt + 1;
                end
            end
        end
        unique case (exp_state)
                HG_VR: exp_light = 6'b100_001;
                HY_VR: exp_light = 6'b010_001;
                HR_VG: exp_light = 6'b001_100;
                HR_VY: exp_light = 6'b001_010;
            endcase
        check();
    endtask

    initial begin
        // 초기화
        errors = 0;
        rst_n = 0; tick = 0;

        // reset
        step(0, 0);

        // tick=1 두 바퀴
        repeat (28) step(1, 1);

        // tick 1, 0 번갈아 한 바퀴 → tick=0 땐 유지
        repeat (14) begin
            step(1, 1);
            step(1, 0);
        end

        // 중간에 reset 8 tick → HR_VG (cnt = 1)에서 리셋 (tick = 1이어도 리셋 우선)
        repeat (8) step(1, 1);
        step(0, 1);
        repeat (3) step(1, 1);

        // random 50회
        repeat (50) step(1, $urandom);

        // 종료
        if (errors == 0) $display("[TB] PASS");
        else             $display("[TB] FAIL: errors=%0d", errors);
        $finish;
    end
endmodule
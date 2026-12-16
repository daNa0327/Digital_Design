module tb_dff;
    logic clk;
    logic rst_n;
    logic d;

    logic q_sync, q_async;

    dff #(.ASYNC(0)) dut_sync (.q(q_sync), .*);
    dff #(.ASYNC(1)) dut_async (.q(q_async), .*);

    initial clk = 0;
    always #5 clk = ~clk;

    logic exp_sync, exp_async;
    int errors;

    task automatic check();
        if (q_sync !== exp_sync) begin
            errors++;
            $display("CHECK_FAIL t=%0t dut=SYNC rst_n=%b d=%b exp=%b got=%b",
                    $time, rst_n, d, exp_sync, q_sync);
        end
        if (q_async !== exp_async) begin
            errors++;
            $display("CHECK_FAIL t=%0t dut=ASYNC rst_n=%b d=%b exp=%b got=%b",
                    $time, rst_n, d, exp_async, q_async);
        end
    endtask

    task automatic step(input logic rst_n_, input logic d_);
        @(negedge clk); rst_n = rst_n_; d = d_; 
        @(posedge clk); #1; 
        exp_sync  = rst_n ? d : 1'b0;
        exp_async = rst_n ? d : 1'b0;
        check();
    endtask

    // 엣지 사이 리셋
    // 비동기 일 때는 rst_n이 내려가면 즉시 q = 0이고 
    // 동기 일 때는 rst_n이 내려가도 다음 posedge까지 q 유지 이후 q = 0
    task automatic reset_mid();
        @(negedge clk); #2; // negedge와 다음 posedge 사이 (주기 10 ns → posedge까지 3 ns 남음)
        rst_n = 1'b0;       // reset
        exp_async = 1'b0;   // async는 즉시 0
        #1; check();        // sync는  q 유지
        @(posedge clk); #1;
        exp_sync = 1'b0;    // sync는 posedge에서야 0
        check();
    endtask

    initial begin
        // 초기화
        errors = 0;
        rst_n = 0; d = 0;

        // 시나리오
        step(0, 0); step(0, 1);
        step(1, 0); step(1, 1);
        reset_mid();
        step(0, 0); step(0, 1);
        step(1, 0); step(1, 1);

        // 종료
        if (errors == 0) $display("[TB] PASS");
        else             $display("[TB] FAIL: errors=%0d", errors);
        $finish;
    end
endmodule
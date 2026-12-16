module tb_jkff;
    logic clk;
    logic rst_n;
    logic j, k;

    logic q;

    jkff dut (.*);

    initial clk = 0;
    always #5 clk = ~clk;

    logic exp;
    int errors;

    task automatic check();
        if (q !== exp) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=q rst_n=%b j=%b k=%b exp=%b got=%b",
                    $time, rst_n, j, k, exp, q);
        end
    endtask

    task automatic step(input logic rst_n_, input logic j_, input logic k_);
        @(negedge clk); rst_n = rst_n_; j = j_; k = k_;
        @(posedge clk); #1; 
        exp = rst_n ? ((j & ~exp) | (~k & exp)) : 1'b0 ; // JK 플립플롭 특성 방정식 Q⁺ = JQ' + K'Q
        check();
    endtask

    initial begin
        // 초기화
        errors = 0;
        rst_n = 0; j = 0; k = 0;

        // 시나리오
        step(0, 1, 1);  // reset
        step(1, 0, 0);  // 1: q0-00         유지
        step(1, 0, 1);  // 2: q0-01         0
        step(1, 1, 0);  // 3: q0-10 → q=1   1
        step(1, 0, 0);  // 4: q1-00         유지
        step(1, 1, 0);  // 5: q1-10         1
        step(1, 0, 1);  // 6: q1-01 → q=0   0
        step(1, 1, 1);  // 7: q0-11 → q=1   반전
        step(1, 1, 1);  // 8: q1-11 → q=0   반전

        // 종료
        if (errors == 0) $display("[TB] PASS");
        else             $display("[TB] FAIL: errors=%0d", errors);
        $finish;
    end
endmodule
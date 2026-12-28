module tb_tff;
    logic clk;
    logic rst_n;
    logic t;

    logic q;

    tff dut (.*);

    initial clk = 0;
    always #5 clk = ~clk;

    logic exp;
    int errors;

    task automatic check();
        if (q !== exp) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=q rst_n=%b t=%b exp=%b got=%b",
                    $time, rst_n, t, exp, q);
        end
    endtask

    task automatic step(input logic rst_n_, input logic t_);
        @(negedge clk); rst_n = rst_n_; t = t_;
        @(posedge clk); #1; 
        exp = rst_n ? (t_ ^ exp) : 1'b0 ;
        check();
    endtask

    initial begin
        // 초기화
        errors = 0;
        rst_n = 0; t = 0;

        // 시나리오
        step(0, 1);   // reset
        step(1, 0);   // 1: q0-t0       유지
        step(1, 1);   // 2: q0-t1 → q=1 반전
        step(1, 0);   // 3: q1-t0       유지
        step(1, 1);   // 4: q1-t1 → q=0 반전

        // 종료
        if (errors == 0) $display("[TB] PASS");
        else             $display("[TB] FAIL: errors=%0d", errors);
        $finish;
    end
endmodule
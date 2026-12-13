module tb_counter;
    localparam int WIDTH = 4;
    localparam int MAXLEN = 2**WIDTH-1;

    logic clk;
    logic rst;
    logic en;

    logic [WIDTH-1:0] count;
    logic max;

    counter #(.WIDTH(WIDTH)) dut (.*);

    initial clk = 0;
    always #5 clk = ~clk;

    int exp;
    int errors;

    // 지금 DUT 출력이 정답과 같은지 확인
    task automatic check();
        if (count !== exp) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=count exp=%0d got=%0d", $time, exp, count);
        end
        if (max !== (exp == MAXLEN)) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=max exp=%0d got=%0d", $time, (exp == MAXLEN), max);
        end
    endtask

    // 입력 주기 → 클럭 → 정답 갱신 → 비교 (한 클럭 진행 사이클)
    task automatic step(input logic en_);
        @(negedge clk); en = en_;   // 하강 엣지에 변경(레이스 방지)
        @(posedge clk); #1;         // 잠깐 대기
        if (en_) exp = (exp + 1) % (MAXLEN + 1);
        check();
    endtask

    initial begin
        // 초기화
        errors = 0;  exp = 0; en = 0;
        
        // 리셋
        rst = 1;
        repeat (3) @(posedge clk);
        @(negedge clk) rst = 0;
        check();

        // 카운트 / 유지 / wrap-around
        repeat (8)  step(1);
        repeat (8)  step(0);
        repeat (24) step(1);

        // 종료
        if (errors == 0) $display("[TB] PASS");
        else             $display("[TB] FAIL: errors=%0d", errors);
        $finish;
    end
endmodule
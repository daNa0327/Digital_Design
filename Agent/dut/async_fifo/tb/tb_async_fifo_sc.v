`timescale 1ns / 1ps
// NOTE: RTL 파일이 모두 `timescale 1ns/1ps를 쓰므로 TB도 같은 지시문을 쓴다 (xsim은 섞이면 XSIM 43-4099).
// Self-checking testbench for async_fifo (depth 8, 8-bit, wr_ck 10ns / rd_ck 14ns).
// 검증 방식: 블랙박스 스코어보드. 포트만 본다.
//  - 쓰기 수락 = wr_ck 상승 에지에서 wr_en && !full,  읽기 수락 = rd_ck 상승 에지에서 rd_en && !empty (DUT 자신의 플래그 기준)
//  - 수락된 쓰기는 모델 큐에 넣고, 수락된 읽기는 에지 직후 data_out을 모델 큐 앞과 비교한다.
//  - 실제 데이터 수가 8인데 쓰기를 수락하면 오버플로, 0인데 읽기를 수락하면 언더플로 (spec: 둘 다 금지).
//  - 플래그가 보수적인 것(동기화 지연)은 허용하고, 충분히 기다린 뒤의 empty/full 값만 검사한다.
// 두 클럭의 상승 에지가 같은 시각에 오지 않도록 rd_ck를 1ns 늦게 시작한다 (모델 갱신 순서가 시뮬레이터에 의존하지 않게).

module async_fifo_sc_tb;
    reg        wr_ck, rd_ck, reset;
    reg        wr_en, rd_en;
    reg  [7:0] data_in;
    wire [7:0] data_out;
    wire       full, empty;

    async_fifo dut (
        .wr_ck(wr_ck), .rd_ck(rd_ck), .reset(reset),
        .wr_en(wr_en), .rd_en(rd_en),
        .data_in(data_in), .data_out(data_out),
        .full(full), .empty(empty)
    );

    // ---------------- 클럭 ----------------
    initial wr_ck = 0;
    always #5 wr_ck = ~wr_ck;                       // 상승 에지 5, 15, 25, ... (10의 배수 + 5)
    initial begin rd_ck = 0; #1; forever #7 rd_ck = ~rd_ck; end   // 상승 에지 8, 22, 36, ... (항상 짝수)

    // ---------------- 검사 집계 ----------------
    integer n_checks;
    integer n_mismatch;
    initial begin n_checks = 0; n_mismatch = 0; end

    task check;
        input [8*24-1:0] sig;
        input [31:0]     exp;
        input [31:0]     got;
        input [8*48-1:0] ctx;
        begin
            n_checks = n_checks + 1;
            if (exp !== got) begin
                n_mismatch = n_mismatch + 1;
                if (n_mismatch <= 10)
                    $display("CHECK_FAIL t=%0t sig=%0s exp=%0h got=%0h (%0s)", $time, sig, exp, got, ctx);
            end
        end
    endtask

    // ---------------- 모델 큐 ----------------
    reg [7:0] q [0:1023];
    integer   q_head, q_tail;                       // 실제 데이터 수 = q_tail - q_head
    integer   n_wr_acc, n_rd_acc;
    reg [8*48-1:0] ctx;

    initial begin q_head = 0; q_tail = 0; n_wr_acc = 0; n_rd_acc = 0; end

    // 쓰기 쪽 스코어보드
    always @(posedge wr_ck) begin
        if (!reset && wr_en && !full) begin
            $sformat(ctx, "count=%0d wr_en=1 full=0", q_tail - q_head);
            check("full", 1, (q_tail - q_head) < 8, ctx);           // 데이터 8개인데 쓰기 수락이면 오버플로
            if ((q_tail - q_head) < 8) begin
                q[q_tail % 1024] = data_in;
                q_tail = q_tail + 1;
            end
            n_wr_acc = n_wr_acc + 1;
        end
    end

    // 읽기 쪽 스코어보드
    reg       rd_acc;
    reg [7:0] rd_exp;
    reg       rd_has;
    always @(posedge rd_ck) begin
        rd_acc = !reset && rd_en && !empty;
        rd_has = (q_tail - q_head) > 0;
        if (rd_acc) begin
            n_rd_acc = n_rd_acc + 1;
            $sformat(ctx, "count=%0d rd_en=1 empty=0", q_tail - q_head);
            check("empty", 1, rd_has, ctx);                          // 데이터 0개인데 읽기 수락이면 언더플로
            if (rd_has) begin
                rd_exp = q[q_head % 1024];
                q_head = q_head + 1;
                #1;
                $sformat(ctx, "read#%0d count_after=%0d", n_rd_acc, q_tail - q_head);
                check("data_out", rd_exp, data_out, ctx);
            end
        end
    end

    // ---------------- 자극 태스크 ----------------
    // 쓰기 쪽 입력은 wr_ck 하강 에지에서, 읽기 쪽 입력은 rd_ck 하강 에지에서 바꾼다.
    integer i, k;
    reg [7:0] next_data;

    task write_burst;                               // n개 연속 쓰기 시도 (full이면 DUT가 무시)
        input integer n;
        begin
            for (k = 0; k < n; k = k + 1) begin
                @(negedge wr_ck); wr_en = 1; data_in = next_data; next_data = next_data + 8'h01;
            end
            @(negedge wr_ck); wr_en = 0;
        end
    endtask

    task read_burst;                                // n 사이클 연속 읽기 시도 (empty면 DUT가 무시)
        input integer n;
        begin
            for (k = 0; k < n; k = k + 1) begin
                @(negedge rd_ck); rd_en = 1;
            end
            @(negedge rd_ck); rd_en = 0;
        end
    endtask

    task wait_sync;                                 // 양쪽 동기화 지연이 끝날 만큼 대기
        begin
            repeat (6) @(negedge rd_ck);
            repeat (6) @(negedge wr_ck);
        end
    endtask

    task expect_flags;
        input exp_empty;
        input exp_full;
        input [8*24-1:0] where;
        begin
            $sformat(ctx, "%0s count=%0d", where, q_tail - q_head);
            check("empty_settled", exp_empty, empty, ctx);
            check("full_settled",  exp_full,  full,  ctx);
        end
    endtask

    task do_reset;
        begin
            @(negedge wr_ck); reset = 1; wr_en = 0; rd_en = 0;
            #30;
            q_head = 0; q_tail = 0;                 // 리셋으로 FIFO는 빈다
            reset = 0;
            wait_sync;
        end
    endtask

    // ---------------- 시나리오 ----------------
    integer seed;
    initial begin
        $timeformat(-9, 0, " ns", 0);
        reset = 0; wr_en = 0; rd_en = 0; data_in = 8'h00; next_data = 8'h01; seed = 7;
        #2 reset = 1;

        // 1. 리셋 직후
        #30;
        $sformat(ctx, "during reset");
        check("empty_reset", 1, empty, ctx);
        check("full_reset",  0, full,  ctx);
        reset = 0;
        wait_sync;
        expect_flags(1, 0, "after reset");

        // 2. 한 개 쓰고 한 개 읽기
        write_burst(1);
        wait_sync;
        expect_flags(0, 0, "one item");
        read_burst(4);                              // 1개만 수락되어야 함
        wait_sync;
        expect_flags(1, 0, "one item read");

        // 3. 가득 채우기 (10번 시도, 8개만 수락) 후 비우기
        write_burst(10);
        wait_sync;
        expect_flags(0, 1, "filled");
        read_burst(12);                             // 8개만 수락되어야 함
        wait_sync;
        expect_flags(1, 0, "drained");

        // 4. 빈 상태에서 읽기 시도
        read_burst(5);
        wait_sync;
        expect_flags(1, 0, "underflow attempt");

        // 5. 동시 쓰기/읽기 (양쪽 연속)
        fork
            write_burst(20);
            begin repeat (3) @(negedge rd_ck); read_burst(30); end
        join
        wait_sync;
        read_burst(12);
        wait_sync;
        expect_flags(1, 0, "stream drained");

        // 6. 랜덤 쓰기/읽기 (고정 seed)
        fork
            begin
                for (i = 0; i < 120; i = i + 1) begin
                    @(negedge wr_ck); wr_en = ($random(seed) % 3) != 0; data_in = next_data;
                    if (wr_en) next_data = next_data + 8'h01;
                end
                @(negedge wr_ck); wr_en = 0;
            end
            begin
                for (i = 0; i < 90; i = i + 1) begin
                    @(negedge rd_ck); rd_en = ($random(seed) % 2) != 0;
                end
                @(negedge rd_ck); rd_en = 0;
            end
        join
        wait_sync;
        read_burst(16);
        wait_sync;
        expect_flags(1, 0, "random drained");

        // 7. 데이터가 있는 상태에서 리셋
        write_burst(5);
        do_reset;
        expect_flags(1, 0, "reset with data");
        write_burst(3);
        wait_sync;
        read_burst(6);
        wait_sync;
        expect_flags(1, 0, "after reset reuse");

        $display("CHECKS total=%0d mismatches=%0d (writes=%0d reads=%0d)", n_checks, n_mismatch, n_wr_acc, n_rd_acc);
        if (n_mismatch == 0) $display("[TB] PASS");
        else                 $display("[TB] FAIL: %0d mismatches", n_mismatch);
        $finish;
    end

    // watchdog (정상 종료는 약 10us)
    initial begin
        #50000;
        $display("[TB] FAIL: watchdog timeout");
        $finish;
    end
endmodule

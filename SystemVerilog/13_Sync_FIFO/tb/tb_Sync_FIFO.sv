module tb_sync_fifo;
    localparam int WIDTH = 8;
    localparam int DEPTH = 8;

    logic clk;
    logic rst_n;

    logic wr_en;
    logic rd_en;

    logic [WIDTH-1:0] wr_data;
    logic [WIDTH-1:0] rd_data;

    logic full;
    logic empty;

    sync_fifo #(.WIDTH(WIDTH), .DEPTH(DEPTH)) dut (.*);

    initial clk = 0;
    always #5 clk = ~clk;

    int errors, checks;
    logic [WIDTH-1:0] exp_mem [$];
    logic [WIDTH-1:0] exp_data;

    task automatic check(bit do_rd_);
        checks++;
        if (do_rd_ && (rd_data !== exp_data)) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=rd_data exp=%h got=%h", $time, exp_data, rd_data);
        end
        if (full !== (exp_mem.size() == DEPTH)) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=full exp=%b got=%b", $time, (exp_mem.size() == DEPTH), full);
        end
        if (empty !== (exp_mem.size() == 0)) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=empty exp=%b got=%b", $time, (exp_mem.size() == 0), empty);
        end
    endtask

    task automatic step(logic wr_en_, logic rd_en_, logic [WIDTH-1:0] wr_data_);
        bit do_wr_, do_rd_;
        @(negedge clk); wr_en = wr_en_; rd_en = rd_en_; wr_data = wr_data_;
        do_wr_ = wr_en && !(exp_mem.size() == DEPTH);
        do_rd_ = rd_en && !(exp_mem.size() == 0);
        if (do_wr_) exp_mem.push_back(wr_data);
        if (do_rd_) exp_data = exp_mem.pop_front();
        @(posedge clk); #1;
        check(do_rd_);
    endtask

    initial begin
        // reset
        rst_n = 0; wr_en = 0; rd_en = 0; wr_data = 0;
        repeat (2) @(negedge clk);
        rst_n = 1;

        // 시나리오
        repeat (10) step(1, 0, $urandom);   // full될 때까지 쓰기 -> 마지막 2번은 무시
        repeat (10) step(0, 1, 0);          // empty될 때 까지 읽기 -> 마지막 2번은 무시
        step(1, 1, $urandom);               // empty일 때 동시 -> 쓰기만
        repeat (50) step($urandom, $urandom, $urandom);

        // 종료
        if (errors == 0 && checks > 0) $display("[TB] PASS: errors=%0d checks=%0d", errors, checks);
        else                           $display("[TB] FAIL: errors=%0d checks=%0d", errors, checks);
        $finish;
    end
endmodule
module tb_async_fifo;
    localparam int WIDTH = 8;
    localparam int DEPTH = 8;

    logic wr_clk,   rd_clk;
    logic wr_rst_n, rd_rst_n;
    logic wr_en,    rd_en;

    logic [WIDTH-1:0] wr_data;
    logic [WIDTH-1:0] rd_data;

    logic full;
    logic empty;
    
    async_fifo #(.WIDTH(WIDTH), .DEPTH(DEPTH)) dut (.*);

    initial wr_clk = 0;
    initial rd_clk = 0;
    always #5 wr_clk = ~wr_clk;
    always #7 rd_clk = ~rd_clk;

    int errors, checks;
    logic [WIDTH-1:0] exp_mem [$];
    logic [WIDTH-1:0] exp_data;

    task automatic write(input logic wr_en_, logic [WIDTH-1:0] wr_data_);
        bit do_wr_;
        @(negedge wr_clk); wr_en = wr_en_; wr_data = wr_data_;
        do_wr_ = wr_en && !full;
        if (do_wr_) exp_mem.push_back(wr_data);
    endtask

    task automatic read(input logic rd_en_);
        bit do_rd_;
        @(negedge rd_clk); rd_en = rd_en_;
        do_rd_ = rd_en && !empty;
        if (do_rd_) exp_data = exp_mem.pop_front();
        @(posedge rd_clk); #1;
        if (do_rd_) begin
            checks++;
            if (rd_data !== exp_data) begin
                errors++;
                $display("CHECK_FAIL t=%0t sig=rd_data exp=%h got=%h", $time, exp_data, rd_data);
            end
        end
    endtask

    initial begin
        // reset
        wr_rst_n = 0; rd_rst_n = 0; wr_en = 0; rd_en = 0; wr_data = 0;
        repeat (2) @(negedge wr_clk); wr_rst_n = 1;
        repeat (2) @(negedge rd_clk); rd_rst_n = 1;

        // 1. full될 때까지 쓰기 -> 마지막 2번은 무시
        repeat (10) write(1, $urandom);
        write(0, 0);
        if (full !== 1'b1 || exp_mem.size() != DEPTH) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=full exp=1 got=%b", $time, full);
        end

        // 2. empty될 때까지 읽기 -> 마지막 2번은 무시
        repeat (10) read(1);
        read(0);
        if (empty !== 1'b1) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=empty exp=1 got=%b", $time, empty);
        end

        // 3. 동시에 쓰기, 읽기 50회씩
        fork
            begin
                repeat (50) write(1, $urandom);
                write(0, 0);
            end
            begin
                repeat (50) read(1);
                read(0);
            end
        join

        // 4. 남은 데이터 모두 읽기 20회
        repeat (20) read(1);
        read(0);

        // 종료
        if (errors == 0 && checks > 0 && exp_mem.size() == 0)
            $display("[TB] PASS: errors=%0d checks=%0d", errors, checks);
        else
            $display("[TB] FAIL: errors=%0d checks=%0d left=%0d", errors, checks, exp_mem.size());
        $finish;
    end
endmodule
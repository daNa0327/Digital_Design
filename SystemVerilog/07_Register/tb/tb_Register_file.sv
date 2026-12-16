module tb_register_file;
    localparam int WIDTH = 8;
    localparam int DEPTH = 4;

    logic clk;
    logic rst_n;

    logic [$clog2(DEPTH)-1:0] raddr1;
    logic [$clog2(DEPTH)-1:0] raddr2;
    logic [WIDTH-1:0] rdata1;
    logic [WIDTH-1:0] rdata2;

    logic we;
    logic [$clog2(DEPTH)-1:0] waddr;
    logic [WIDTH-1:0] wdata;

    register_file #(.WIDTH(WIDTH), .DEPTH(DEPTH)) dut (.*);

    initial clk = 0;
    always #5 clk = ~clk;

    logic [WIDTH-1:0] ref_mem [DEPTH];
    int errors;

    task automatic check();
        if (rdata1 !== ref_mem[raddr1]) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=rdata1 raddr=%b rst_n=%b we=%b exp=%b got=%b",
                    $time, raddr1, rst_n, we, ref_mem[raddr1], rdata1);
        end
        if (rdata2 !== ref_mem[raddr2]) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=rdata2 raddr=%b rst_n=%b we=%b exp=%b got=%b",
                    $time, raddr2, rst_n, we, ref_mem[raddr2], rdata2);
        end
    endtask

    task automatic step(input logic rst_n_, logic we_, logic [$clog2(DEPTH)-1:0] raddr1_, logic [$clog2(DEPTH)-1:0] raddr2_, logic [$clog2(DEPTH)-1:0] waddr_, logic [WIDTH-1:0] wdata_);
        @(negedge clk); rst_n = rst_n_; we = we_; raddr1 = raddr1_; raddr2 = raddr2_; waddr = waddr_; wdata = wdata_;
        if (rst_n_) begin #1; check(); end // posedge 전에도 읽기가 즉시 옛 값을 내보내는지 확인
        @(posedge clk); #1;
        if (!rst_n_) ref_mem = '{default: '0};
        else if (we_ && (waddr_ != 0)) ref_mem[waddr_] = wdata_;
        check();
    endtask

    initial begin
        // 초기화
        errors = 0;     

        // reset
        step(0, 0, 0, 0, 0, 8'h00);

        // waddr=0 → 무시
        step(1, 1, 0, 0, 0, 8'hAA);  // x0에 AA를 써도 읽으면 0

        // waddr=1,2,3 → 전부 쓰기 11,22,33
        step(1, 1, 0, 0, 1, 8'h11);
        step(1, 1, 0, 0, 2, 8'h22);
        step(1, 1, 0, 0, 3, 8'h33);

        // raddr1=1 raddr2=2 → 읽기 11, 22
        step(1, 0, 1, 2, 0, 8'h00);
        // raddr1=3 raddr2=0 → 읽기 33, 0
        step(1, 0, 3, 0, 0, 8'h00);

        // waddr=1 raddr1=1 raddr2=1 → posedge 전: 11 (옛 값) / posedge 후: 55
        step(1, 1, 1, 1, 1, 8'h55);

        // we=0 → 유지 22
        step(1, 0, 2, 2, 2, 8'hEE);

        // reset
        step(0, 1, 1, 3, 3, 8'hFF);

        // Random 50회
        repeat (50) step(1, $urandom, $urandom, $urandom, $urandom, $urandom);

        // 종료
        if (errors == 0) $display("[TB] PASS");
        else             $display("[TB] FAIL: errors=%0d", errors);
        $finish;
    end
endmodule
module tb_register_if;
    localparam int WIDTH = 8;
    localparam int DEPTH = 4;

    logic clk;

    rf_if #(.WIDTH(WIDTH), .DEPTH(DEPTH)) bus (clk);

    register_file #(.WIDTH(WIDTH), .DEPTH(DEPTH)) dut (
        .clk(clk),
        .rst_n(bus.rst_n),
        .we(bus.we),
        .raddr1(bus.raddr1),
        .raddr2(bus.raddr2),
        .rdata1(bus.rdata1),
        .rdata2(bus.rdata2),
        .waddr(bus.waddr),
        .wdata(bus.wdata)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    logic [WIDTH-1:0] ref_mem [DEPTH];
    int errors;

    task automatic check(input logic [WIDTH-1:0] rdata1_, rdata2_);
        if (rdata1_ !== ref_mem[bus.raddr1]) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=rdata1 raddr=%b rst_n=%b we=%b exp=%b got=%b",
                    $time, bus.raddr1, bus.rst_n, bus.we, ref_mem[bus.raddr1], rdata1_);
        end
        if (rdata2_ !== ref_mem[bus.raddr2]) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=rdata2 raddr=%b rst_n=%b we=%b exp=%b got=%b",
                    $time, bus.raddr2, bus.rst_n, bus.we, ref_mem[bus.raddr2], rdata2_);
        end
    endtask

    task automatic step(input logic rst_n_, logic we_, logic [$clog2(DEPTH)-1:0] raddr1_, logic [$clog2(DEPTH)-1:0] raddr2_, logic [$clog2(DEPTH)-1:0] waddr_, logic [WIDTH-1:0] wdata_);
        @(bus.cb); bus.cb.rst_n <= rst_n_; bus.cb.we <= we_; bus.cb.raddr1 <= raddr1_; bus.cb.raddr2 <= raddr2_; bus.cb.waddr <= waddr_; bus.cb.wdata <= wdata_;
        @(bus.cb); if (rst_n_) check(bus.cb.rdata1, bus.cb.rdata2); // 옛 값 체크
        if (!rst_n_) ref_mem = '{default: '0};
        else if (we_ && (waddr_ != 0)) ref_mem[waddr_] = wdata_;
        #1 check(bus.rdata1, bus.rdata2);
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
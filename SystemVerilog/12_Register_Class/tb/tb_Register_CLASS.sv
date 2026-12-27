module tb_register_class;
    import rf_pkg::*;

    localparam int WIDTH = 8;
    localparam int DEPTH = 4;
    localparam int N = 50;

    mailbox #(rf_txn) mb1;
    rf_gen gen;
    rf_drv drv;

    mailbox #(rf_txn) mb2;
    rf_mon mon;
    rf_scb scb;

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

    initial begin
        mb1 = new();
        gen = new(mb1);
        drv = new(bus, mb1);

        mb2 = new();
        mon = new(bus, mb2);
        scb = new(mb2);

        // reset
        bus.cb.rst_n  <= 0; 
        bus.cb.we     <= 0;
        bus.cb.raddr1 <= 0;
        bus.cb.raddr2 <= 0;
        repeat (2) @(bus.cb); 
        bus.cb.rst_n  <= 1;

        // 실행
        fork 
            drv.run();
            mon.run();
            scb.run();
        join_none
        gen.run(N); // Random N회
        
        // 종료
        repeat (N+2) @(bus.cb);
        if (scb.errors == 0 && scb.checks > 0) $display("[TB] PASS: errors=%0d checks=%0d", scb.errors, scb.checks);
        else                                   $display("[TB] FAIL: errors=%0d checks=%0d", scb.errors, scb.checks);
        $display("[TB] coverage=%0.2f%% we_x_waddr=%0.2f%%", 
                scb.cg.get_inst_coverage(), scb.cg.x_we_waddr.get_inst_coverage());
        $finish;
    end
endmodule
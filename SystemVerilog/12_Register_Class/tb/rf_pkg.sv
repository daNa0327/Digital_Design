package rf_pkg;
    // 동작 하나(we, 주소, 데이터)와 읽은 결과를 담는다.
    class rf_txn; // transaction
        localparam int WIDTH = 8;
        localparam int DEPTH = 4;

        rand bit [$clog2(DEPTH)-1:0] raddr1;
        rand bit [$clog2(DEPTH)-1:0] raddr2;

        rand bit we;
        rand bit [$clog2(DEPTH)-1:0] waddr;
        rand bit [WIDTH-1:0] wdata;

        logic [WIDTH-1:0] rdata1;
        logic [WIDTH-1:0] rdata2;

        constraint c_we { we dist {1 := 70, 0 := 30}; }
    endclass    

    // 랜덤 rf_txn을 만들어 driver 쪽 상자에 넣는다
    class rf_gen; // generator
        mailbox #(rf_txn) mb;

        function new(mailbox #(rf_txn) mb);
            this.mb = mb;
        endfunction

        task run(int n);
            rf_txn t;
            for (int i = 0; i < n; i++) begin 
                t = new();
                if (!t.randomize()) $fatal(1, "randomize failed");
                mb.put(t);
            end
        endtask
    endclass

    // 상자에서 rf_txn을 꺼내 신호로 DUT에 넣는다
    class rf_drv; // driver
        virtual rf_if vif;
        mailbox #(rf_txn) mb;

        function new(virtual rf_if vif, mailbox #(rf_txn) mb);
            this.vif = vif;
            this.mb  = mb; 
        endfunction

        task run();
            rf_txn t;
            forever begin
                mb.get(t);
                @(vif.cb);
                vif.cb.we     <= t.we; 
                vif.cb.waddr  <= t.waddr; 
                vif.cb.wdata  <= t.wdata;
                vif.cb.raddr1 <= t.raddr1; 
                vif.cb.raddr2 <= t.raddr2; 
            end
        endtask
    endclass

    // 매 클럭 신호를 관찰해 rf_txn에 담고 scoreboard 쪽 상자에 넣는다
    class rf_mon; // monitor
        virtual rf_if vif;
        mailbox #(rf_txn) mb;

        function new(virtual rf_if vif, mailbox #(rf_txn) mb);
            this.vif = vif;
            this.mb  = mb; 
        endfunction

        task run();
            rf_txn t;
            forever begin
                @(vif.cb); t = new();
                t.we     = vif.we;     // output은 쓰기만 가능 → cb 없이 읽음
                t.waddr  = vif.waddr; 
                t.wdata  = vif.wdata;
                t.raddr1 = vif.raddr1; 
                t.raddr2 = vif.raddr2; 
                t.rdata1 = vif.cb.rdata1;
                t.rdata2 = vif.cb.rdata2;
                mb.put(t);
            end
        endtask
    endclass

    // 상자에서 꺼낸 rf_txn이 맞는지 ref_mem과 비교한다
    class rf_scb; // scoreboard
        localparam int WIDTH = 8;
        localparam int DEPTH = 4;

        mailbox #(rf_txn) mb;
        logic [WIDTH-1:0] ref_mem [DEPTH] = '{default: '0};
        int errors;
        int checks;
        
        function new(mailbox #(rf_txn) mb);
            this.mb = mb;
            cg = new();
        endfunction

        rf_txn t;
        covergroup cg;
            cp_we:      coverpoint t.we;
            cp_waddr:   coverpoint t.waddr;
            x_we_waddr: cross cp_we, cp_waddr;
        endgroup

        task run();
            forever begin
                mb.get(t);
                if (t.rdata1 !== ref_mem[t.raddr1]) begin
                    errors++;
                    $display("CHECK_FAIL t=%0t sig=rdata1 raddr=%b we=%b exp=%b got=%b",
                            $time, t.raddr1, t.we, ref_mem[t.raddr1], t.rdata1);
                end
                if (t.rdata2 !== ref_mem[t.raddr2]) begin
                    errors++;
                    $display("CHECK_FAIL t=%0t sig=rdata2 raddr=%b we=%b exp=%b got=%b",
                            $time, t.raddr2, t.we, ref_mem[t.raddr2], t.rdata2);
                end
                if (t.we && (t.waddr != 0)) ref_mem[t.waddr] = t.wdata;
                checks++;
                cg.sample();
            end
        endtask
    endclass
endpackage
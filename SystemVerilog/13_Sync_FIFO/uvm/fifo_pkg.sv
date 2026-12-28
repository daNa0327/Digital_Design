package fifo_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"
    
    localparam int WIDTH = 8;
    localparam int DEPTH = 8;

    class fifo_item extends uvm_sequence_item;
        `uvm_object_utils(fifo_item)

        rand bit wr_en, rd_en;
        rand bit [WIDTH-1:0] wr_data;

        logic [WIDTH-1:0] rd_data;
        logic full, empty;

        function new(string name = "fifo_item");
            super.new(name);
        endfunction

        function string convert2string();
            return $sformatf("wr_en=%0b rd_en=%0b wr_data=%0h rd_data=%0h full=%0b empty=%0b",
                            wr_en, rd_en, wr_data, rd_data, full, empty);
        endfunction
    endclass

    class fifo_seq extends uvm_sequence #(fifo_item);
        `uvm_object_utils(fifo_seq)

        function new(string name = "fifo_seq");
            super.new(name);
        endfunction

        task body();
            fifo_item item;
            repeat (50) begin
                item = fifo_item::type_id::create("item"); // 객체 만들기
                start_item(item);     // driver가 달라고 할 때까지 기다림
                if (!item.randomize()) 
                    `uvm_fatal("SEQ", "randomize failed") // 랜덤 값 만들기
                finish_item(item);    // 보내고 item_done까지 기다림
            end
        endtask
    endclass

    class fifo_wr_seq extends uvm_sequence #(fifo_item);
        `uvm_object_utils(fifo_wr_seq)

        function new(string name = "fifo_wr_seq");
            super.new(name);
        endfunction

        task body();
            fifo_item item;
            repeat (50) begin
                item = fifo_item::type_id::create("item");
                start_item(item);
                if (!item.randomize() with { wr_en dist {1 := 7, 0 := 3}; rd_en dist {1 := 3, 0 := 7}; }) 
                    `uvm_fatal("SEQ", "randomize failed")
                finish_item(item);
            end
        endtask
    endclass

    class fifo_rd_seq extends uvm_sequence #(fifo_item);
        `uvm_object_utils(fifo_rd_seq)

        function new(string name = "fifo_rd_seq");
            super.new(name);
        endfunction

        task body();
            fifo_item item;
            repeat (50) begin
                item = fifo_item::type_id::create("item");
                start_item(item);
                if (!item.randomize() with { rd_en dist {1 := 7, 0 := 3}; wr_en dist {1 := 3, 0 := 7}; }) 
                    `uvm_fatal("SEQ", "randomize failed")
                finish_item(item);
            end
        endtask
    endclass

    class fifo_driver extends uvm_driver #(fifo_item);
        `uvm_component_utils(fifo_driver)

        virtual fifo_if vif;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            if (!uvm_config_db#(virtual fifo_if)::get(this, "", "vif", vif)) // top이 "vif"라는 이름으로 저장하고, driver가 같은 이름으로 꺼냄
                `uvm_fatal("DRV", "vif not found")
        endfunction

        task run_phase(uvm_phase phase);
            vif.cb.wr_en <= 0; vif.cb.rd_en <= 0;
            wait (vif.rst_n); @(vif.cb);
            forever begin
                seq_item_port.get_next_item(req); // req: uvm_driver에 이미 선언된 변수
                vif.cb.wr_en   <= req.wr_en;
                vif.cb.rd_en   <= req.rd_en;
                vif.cb.wr_data <= req.wr_data;
                @(vif.cb);
                seq_item_port.item_done();
            end
        endtask
    endclass

    class fifo_monitor extends uvm_monitor;
        `uvm_component_utils(fifo_monitor)

        virtual fifo_if vif;
        uvm_analysis_port #(fifo_item) ap;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            ap = new("ap", this);
            if (!uvm_config_db#(virtual fifo_if)::get(this, "", "vif", vif))
                `uvm_fatal("MON", "vif not found")
        endfunction

        task run_phase(uvm_phase phase);
            fifo_item item;
            forever begin
                @(vif.cb);
                if (!vif.rst_n) continue;
                item = fifo_item::type_id::create("item");
                item.wr_en   = vif.wr_en;
                item.rd_en   = vif.rd_en;
                item.wr_data = vif.wr_data;
                item.rd_data = vif.cb.rd_data;
                item.full    = vif.cb.full;
                item.empty   = vif.cb.empty;
                `uvm_info("MON", item.convert2string(), UVM_HIGH)
                ap.write(item); // 연결된 scoreboard의 write()가 불림
            end
        endtask
    endclass

    class fifo_scoreboard extends uvm_scoreboard;
        `uvm_component_utils(fifo_scoreboard)

        uvm_analysis_imp #(fifo_item, fifo_scoreboard) imp;
        fifo_item cov_item;

        int errors, checks;
        logic [WIDTH-1:0] exp_mem [$];
        logic [WIDTH-1:0] exp_data;
        bit prev_rd;

        function new(string name, uvm_component parent);
            super.new(name, parent);
            cg = new();
        endfunction

        covergroup cg;
            cp_wr:    coverpoint cov_item.wr_en;
            cp_rd:    coverpoint cov_item.rd_en;
            cp_full:  coverpoint cov_item.full;
            cp_empty: coverpoint cov_item.empty;
            x_full:   cross cp_wr, cp_rd, cp_full;
            x_empty:  cross cp_wr, cp_rd, cp_empty;
        endgroup

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            imp = new("imp", this);
        endfunction

        function void write(fifo_item item);
            bit do_wr_, do_rd_;
            checks++;
            cov_item = item;
            cg.sample();
            if (prev_rd && (item.rd_data !== exp_data)) begin
                errors++;
               `uvm_error("SCB", $sformatf("sig=rd_data exp=%h got=%h", exp_data, item.rd_data))
            end
            if (item.full !== (exp_mem.size() == DEPTH)) begin
                errors++;
                `uvm_error("SCB", $sformatf("sig=full exp=%h got=%h", (exp_mem.size() == DEPTH), item.full))
            end
            if (item.empty !== (exp_mem.size() == 0)) begin
                errors++;
                `uvm_error("SCB", $sformatf("sig=empty exp=%h got=%h", (exp_mem.size() == 0), item.empty))
            end

            do_wr_ = item.wr_en && !(exp_mem.size() == DEPTH);
            do_rd_ = item.rd_en && !(exp_mem.size() == 0);
            if (do_wr_) exp_mem.push_back(item.wr_data);
            if (do_rd_) exp_data = exp_mem.pop_front();

            prev_rd = do_rd_;
        endfunction

        function void report_phase(uvm_phase phase);
            if (errors == 0 && checks > 0) `uvm_info("SCB", $sformatf("PASS: errors=%0d checks=%0d", errors, checks), UVM_LOW)
            else                           `uvm_error("SCB", $sformatf("FAIL: errors=%0d checks=%0d", errors, checks))
            `uvm_info("SCB", $sformatf("coverage=%0.2f%% x_full=%0.2f%% x_empty=%0.2f%%", 
                     cg.get_inst_coverage(), cg.x_full.get_inst_coverage(), cg.x_empty.get_inst_coverage()), UVM_LOW)
        endfunction
    endclass

    class fifo_agent extends uvm_agent;
        `uvm_component_utils(fifo_agent)

        uvm_sequencer #(fifo_item) sqr;
        fifo_driver   drv;
        fifo_monitor  mon;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            sqr = uvm_sequencer#(fifo_item)::type_id::create("sqr", this);
            drv = fifo_driver::type_id::create("drv", this);
            mon = fifo_monitor::type_id::create("mon", this);
        endfunction

        function void connect_phase(uvm_phase phase);
            super.connect_phase(phase);
            drv.seq_item_port.connect(sqr.seq_item_export); // driver의 요청이 sqr로 감
        endfunction
    endclass

    class fifo_env extends uvm_env;
        `uvm_component_utils(fifo_env)

        fifo_agent      agt;
        fifo_scoreboard scb;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            agt = fifo_agent::type_id::create("agt", this);
            scb = fifo_scoreboard::type_id::create("scb", this);
        endfunction

        function void connect_phase(uvm_phase phase);
            super.connect_phase(phase);
            agt.mon.ap.connect(scb.imp); // monitor가 내보낸 item이 scb의 write()로 감
        endfunction
    endclass

    class fifo_test extends uvm_test;
        `uvm_component_utils(fifo_test)

        fifo_env env;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            env = fifo_env::type_id::create("env", this);
        endfunction

        task run_phase(uvm_phase phase);
            fifo_seq seq;
            fifo_wr_seq wr_seq;
            fifo_rd_seq rd_seq;

            phase.raise_objection(this);
            seq = fifo_seq::type_id::create("seq");
            wr_seq = fifo_wr_seq::type_id::create("wr_seq");
            rd_seq = fifo_rd_seq::type_id::create("rd_seq");

            seq.start(env.agt.sqr); // 이 sequencer로 body()를 실행하고, 50개가 끝날 때까지 기다림
            wr_seq.start(env.agt.sqr);
            rd_seq.start(env.agt.sqr);
            #20;// 마지막 읽기 결과까지 보려고 두 클럭 더 기다림
            phase.drop_objection(this);
        endtask
    endclass
endpackage
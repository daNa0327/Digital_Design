package fifo_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"

    localparam int WIDTH = 8;
    localparam int DEPTH = 8;

    class wr_item extends uvm_sequence_item;
        `uvm_object_utils(wr_item)

        rand bit wr_en;
        rand bit [WIDTH-1:0] wr_data;
        logic full;

        function new(string name = "wr_item");
            super.new(name);
        endfunction

        function string convert2string();
            return $sformatf("wr_en=%0b wr_data=%0h full=%0b", wr_en, wr_data, full);
        endfunction
    endclass

    class rd_item extends uvm_sequence_item;
        `uvm_object_utils(rd_item)

        rand bit rd_en;
        logic [WIDTH-1:0] rd_data;
        logic empty;

        function new(string name = "rd_item");
            super.new(name);
        endfunction

        function string convert2string();
            return $sformatf("rd_en=%0b rd_data=%0h empty=%0b", rd_en, rd_data, empty);
        endfunction
    endclass

    class wr_seq extends uvm_sequence #(wr_item);
        `uvm_object_utils(wr_seq)
        
        int pct = 50;

        function new(string name = "wr_seq");
            super.new(name);
        endfunction

        task body();
            wr_item item;
            repeat (50) begin
                item = wr_item::type_id::create("item");
                start_item(item);
                if (!item.randomize() with { wr_en dist {1 := pct, 0 := 100 - pct}; })
                    `uvm_fatal("SEQ", "randomize failed")
                finish_item(item);
            end
        endtask
    endclass

    class rd_seq extends uvm_sequence #(rd_item);
        `uvm_object_utils(rd_seq)

        int pct = 50;

        function new(string name = "rd_seq");
            super.new(name);
        endfunction

        task body();
            rd_item item;
            repeat (50) begin
                item = rd_item::type_id::create("item");
                start_item(item);
                if (!item.randomize() with { rd_en dist {1 := pct, 0 := 100 - pct}; })
                    `uvm_fatal("SEQ", "randomize failed")
                finish_item(item);
            end
        endtask
    endclass

    class wr_driver extends uvm_driver #(wr_item);
        `uvm_component_utils(wr_driver)

        virtual fifo_if vif;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            if (!uvm_config_db#(virtual fifo_if)::get(this, "", "vif", vif))
                `uvm_fatal("DRV", "vif not found")
        endfunction

        task run_phase(uvm_phase phase);
            vif.wr_cb.wr_en <= 0;
            wait (vif.wr_rst_n); @(vif.wr_cb);
            forever begin
                seq_item_port.get_next_item(req);
                vif.wr_cb.wr_en   <= req.wr_en;
                vif.wr_cb.wr_data <= req.wr_data;
                @(vif.wr_cb);
                seq_item_port.item_done();
            end
        endtask
    endclass

    class rd_driver extends uvm_driver #(rd_item);
        `uvm_component_utils(rd_driver)

        virtual fifo_if vif;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            if (!uvm_config_db#(virtual fifo_if)::get(this, "", "vif", vif))
                `uvm_fatal("DRV", "vif not found")
        endfunction

        task run_phase(uvm_phase phase);
            vif.rd_cb.rd_en <= 0;
            wait (vif.rd_rst_n); @(vif.rd_cb);
            forever begin
                seq_item_port.get_next_item(req);
                vif.rd_cb.rd_en <= req.rd_en;
                @(vif.rd_cb);
                seq_item_port.item_done();
            end
        endtask
    endclass

    class wr_monitor extends uvm_monitor;
        `uvm_component_utils(wr_monitor)

        virtual fifo_if vif;
        uvm_analysis_port #(wr_item) ap;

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
            wr_item item;
            forever begin
                @(vif.wr_cb);
                if (!vif.wr_rst_n) continue;
                item = wr_item::type_id::create("item");
                item.wr_en   = vif.wr_en;
                item.wr_data = vif.wr_data;
                item.full    = vif.wr_cb.full;
                `uvm_info("MON", item.convert2string(), UVM_HIGH)
                ap.write(item);
            end
        endtask
    endclass

    class rd_monitor extends uvm_monitor;
        `uvm_component_utils(rd_monitor)

        virtual fifo_if vif;
        uvm_analysis_port #(rd_item) ap;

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
            rd_item item;
            forever begin
                @(vif.rd_cb);
                if (!vif.rd_rst_n) continue;
                item = rd_item::type_id::create("item");
                item.rd_en   = vif.rd_en;
                item.rd_data = vif.rd_cb.rd_data;
                item.empty   = vif.rd_cb.empty;
                `uvm_info("MON", item.convert2string(), UVM_HIGH)
                ap.write(item);
            end
        endtask
    endclass

    `uvm_analysis_imp_decl(_wr)
    `uvm_analysis_imp_decl(_rd)

    class fifo_scoreboard extends uvm_scoreboard;
        `uvm_component_utils(fifo_scoreboard)

        uvm_analysis_imp_wr #(wr_item, fifo_scoreboard) wr_imp;
        uvm_analysis_imp_rd #(rd_item, fifo_scoreboard) rd_imp;
        wr_item wr_cov_item;
        rd_item rd_cov_item;

        int errors, checks;
        logic [WIDTH-1:0] exp_mem [$];
        logic [WIDTH-1:0] exp_data;
        bit prev_rd;

        function new(string name, uvm_component parent);
            super.new(name, parent);
            wr_cg = new();
            rd_cg = new();
        endfunction

        covergroup wr_cg;
            cp_wr:    coverpoint wr_cov_item.wr_en;
            cp_full:  coverpoint wr_cov_item.full;
            x_full:   cross cp_wr, cp_full;
        endgroup

        covergroup rd_cg;
            cp_rd:    coverpoint rd_cov_item.rd_en;
            cp_empty: coverpoint rd_cov_item.empty;
            x_empty:  cross cp_rd, cp_empty;
        endgroup

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            wr_imp = new("wr_imp", this);
            rd_imp = new("rd_imp", this);
        endfunction

        function void write_wr(wr_item item);
            bit do_wr_;
            do_wr_ = item.wr_en && !item.full;

            wr_cov_item  = item;
            wr_cg.sample();

            if (do_wr_) begin
                if (exp_mem.size() == DEPTH) begin
                    errors++;
                    `uvm_error("SCB", $sformatf("sig=full exp=%h got=%h", (exp_mem.size() == DEPTH), item.full))
                end
                exp_mem.push_back(item.wr_data);
            end
        endfunction

        function void write_rd(rd_item item);
            bit do_rd_;
            do_rd_ = item.rd_en && !item.empty;

            rd_cov_item  = item;
            rd_cg.sample();

            if (prev_rd) begin
                checks++;
                if (item.rd_data !== exp_data) begin
                    errors++;
                    `uvm_error("SCB", $sformatf("sig=rd_data exp=%h got=%h", exp_data, item.rd_data))
                end
            end
            if (do_rd_) begin
                if (exp_mem.size() == 0) begin
                    errors++;
                `uvm_error("SCB", $sformatf("sig=empty exp=%h got=%h", (exp_mem.size() == 0), item.empty))
                end
                else exp_data = exp_mem.pop_front();
            end
            prev_rd = do_rd_;
        endfunction

        function void report_phase(uvm_phase phase);
            if (errors == 0 && checks > 0 && exp_mem.size() == 0)
                `uvm_info("SCB", $sformatf("PASS: errors=%0d checks=%0d", errors, checks), UVM_LOW)
            else
                `uvm_error("SCB", $sformatf("FAIL: errors=%0d checks=%0d left=%0d", errors, checks, exp_mem.size()))
            `uvm_info("SCB", $sformatf("x_full=%0.2f%% x_empty=%0.2f%%",
                     wr_cg.x_full.get_inst_coverage(), rd_cg.x_empty.get_inst_coverage()), UVM_LOW)
        endfunction
    endclass

    class wr_agent extends uvm_agent;
        `uvm_component_utils(wr_agent)

        uvm_sequencer #(wr_item) sqr;
        wr_driver                drv;
        wr_monitor               mon;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            sqr = uvm_sequencer#(wr_item)::type_id::create("sqr", this);
            drv = wr_driver::type_id::create("drv", this);
            mon = wr_monitor::type_id::create("mon", this);
        endfunction

        function void connect_phase(uvm_phase phase);
            super.connect_phase(phase);
            drv.seq_item_port.connect(sqr.seq_item_export);
        endfunction
    endclass

    class rd_agent extends uvm_agent;
        `uvm_component_utils(rd_agent)

        uvm_sequencer #(rd_item) sqr;
        rd_driver                drv;
        rd_monitor               mon;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            sqr = uvm_sequencer#(rd_item)::type_id::create("sqr", this);
            drv = rd_driver::type_id::create("drv", this);
            mon = rd_monitor::type_id::create("mon", this);
        endfunction

        function void connect_phase(uvm_phase phase);
            super.connect_phase(phase);
            drv.seq_item_port.connect(sqr.seq_item_export);
        endfunction
    endclass

    class fifo_env extends uvm_env;
        `uvm_component_utils(fifo_env)

        wr_agent wr_agt;
        rd_agent rd_agt;
        fifo_scoreboard scb;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            wr_agt = wr_agent::type_id::create("wr_agt", this);
            rd_agt = rd_agent::type_id::create("rd_agt", this);
            scb = fifo_scoreboard::type_id::create("scb", this);
        endfunction

        function void connect_phase(uvm_phase phase);
            super.connect_phase(phase);
            wr_agt.mon.ap.connect(scb.wr_imp);
            rd_agt.mon.ap.connect(scb.rd_imp);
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

        task run_pair(int wr_pct, int rd_pct);
            wr_seq w_seq;
            rd_seq r_seq;
            w_seq = wr_seq::type_id::create("wr_seq");
            r_seq = rd_seq::type_id::create("rd_seq");
            w_seq.pct = wr_pct;
            r_seq.pct = rd_pct;
            fork
                w_seq.start(env.wr_agt.sqr);
                r_seq.start(env.rd_agt.sqr);
            join
        endtask

        task run_phase(uvm_phase phase);
            phase.raise_objection(this);
            run_pair(50, 50);    // 섞어서
            run_pair(90, 20);    // full
            run_pair(20, 90);    // empty
            run_pair(0, 100);    // 남은 데이터 모두 꺼내기
            phase.drop_objection(this);
        endtask
    endclass
endpackage
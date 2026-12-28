// UVM 고정 틀 모음 (복사용). Vivado 프로젝트에는 추가하지 않는다.
// "여기에 ..." 주석이 직접 채울 자리다.

package uvm_example_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"

    // 1. item: 한 클럭에 넣을 값과 나온 결과
    class fifo_item extends uvm_sequence_item;
        `uvm_object_utils(fifo_item)

        // 여기에 신호 6개

        function new(string name = "fifo_item");
            super.new(name);
        endfunction

        // 여기에 convert2string
    endclass

    // 2. sequence: item을 만들어 driver로 보냄
    class fifo_seq extends uvm_sequence #(fifo_item);
        `uvm_object_utils(fifo_seq)

        function new(string name = "fifo_seq");
            super.new(name);
        endfunction

        task body();
            fifo_item item;
            // 여기에 반복 횟수 (repeat)
            begin
                item = fifo_item::type_id::create("item");
                start_item(item);     // driver가 달라고 할 때까지 기다림
                if (!item.randomize())
                    `uvm_fatal("SEQ", "randomize failed")
                finish_item(item);    // 보내고 item_done까지 기다림
            end
        endtask
    endclass

    // 3. driver: item을 받아 interface 신호로 바꿈
    class fifo_driver extends uvm_driver #(fifo_item);
        `uvm_component_utils(fifo_driver)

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
            // 여기에 입력 초기값, 리셋이 풀릴 때까지 기다리기
            forever begin
                seq_item_port.get_next_item(req);   // req: uvm_driver에 이미 선언된 변수
                // 여기에 req 값을 vif.cb로 구동
                @(vif.cb);
                seq_item_port.item_done();
            end
        endtask
    endclass

    // 4. monitor: interface 신호를 읽어 item으로 바꿈 (구동하지 않음)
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
                item = fifo_item::type_id::create("item");
                // 여기에 신호 6개를 item에 담기 (리셋 중이면 건너뛰기)
                ap.write(item);       // 연결된 scoreboard의 write()가 불림
            end
        endtask
    endclass

    // 5. scoreboard: reference model과 비교
    class fifo_scoreboard extends uvm_scoreboard;
        `uvm_component_utils(fifo_scoreboard)

        uvm_analysis_imp #(fifo_item, fifo_scoreboard) imp;

        // 여기에 reference model (queue), errors, checks

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            imp = new("imp", this);
        endfunction

        function void write(fifo_item item);
            // 여기에 비교, reference model 갱신
        endfunction

        function void report_phase(uvm_phase phase);
            // 여기에 PASS/FAIL 출력
        endfunction
    endclass

    // 6. agent: sequencer + driver + monitor
    class fifo_agent extends uvm_agent;
        `uvm_component_utils(fifo_agent)

        uvm_sequencer #(fifo_item) sqr;
        fifo_driver                drv;
        fifo_monitor               mon;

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
            drv.seq_item_port.connect(sqr.seq_item_export);
        endfunction
    endclass

    // 7. env: agent + scoreboard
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
            agt.mon.ap.connect(scb.imp);
        endfunction
    endclass

    // 8. test: env를 만들고 sequence를 실행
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
            seq = fifo_seq::type_id::create("seq");
            phase.raise_objection(this);
            seq.start(env.agt.sqr);
            // 여기에 마지막 결과가 나올 때까지 기다리기
            phase.drop_objection(this);
        endtask
    endclass
endpackage

// 9. top: 클럭, interface, DUT, run_test
module tb_uvm_example;
    import uvm_pkg::*;
    import uvm_example_pkg::*;

    logic clk = 0;
    always #5 clk = ~clk;

    fifo_if vif (clk);

    // 여기에 DUT 연결

    // 여기에 리셋 (vif.rst_n)

    initial begin
        uvm_config_db#(virtual fifo_if)::set(null, "*", "vif", vif);
        run_test("fifo_test");
    end
endmodule

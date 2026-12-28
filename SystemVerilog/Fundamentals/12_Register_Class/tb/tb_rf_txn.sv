// rf_txn이 랜덤 값을 제대로 뽑는지
module tb_rf_txn;
    import rf_pkg::*;
    
    rf_txn t;   // 객체를 가리킬 핸들

    initial begin 
        // 객체 만들기 → 랜덤으로 뽑기 → 출력
        for (int i = 0; i < 10; i++) begin 
            t = new(); // 객체 생성
            if (!t.randomize()) $fatal(1, "randomize failed");
            $display("i=%0d raddr1=%0d raddr2=%0d, we=%0b, waddr=%0d wdata=%h",
                    i, t.raddr1, t.raddr2, t.we, t.waddr, t.wdata);
        end
        $finish;
    end
endmodule
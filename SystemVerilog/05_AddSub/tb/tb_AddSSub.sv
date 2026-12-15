module tb_addsub;
    localparam int WIDTH = 4;

    logic [WIDTH-1:0] a, b;
    logic sub;
    logic [WIDTH-1:0] result;
    logic cout;
    logic ovf;

    addsub #(.WIDTH(WIDTH)) dut (.*);

    int errors;

    task automatic check();
        int exp_result, exp_cout, exp_ovf;
        int ia, ib, tmp;
        int sa, sb, stmp;

        // unsigned 기대값
        ia = a; ib = b;
        tmp = sub ? ia - ib : ia + ib;

        exp_result = tmp[WIDTH-1:0];
        exp_cout = sub ? (ia >= ib) : ((ia + ib) >= 2**WIDTH);

        // signed 기대값
        sa = $signed(a); sb = $signed(b);
        stmp = sub ? sa - sb : sa + sb;

        exp_ovf = (stmp < -(2**(WIDTH-1))) || (stmp > 2**(WIDTH-1) - 1);

        if (result !== exp_result) begin
            errors++;
            $display("CHECK_FAIL t=%0t mode=%s sig=result a=%0d b=%0d exp=%0d got=%0d", 
                    $time, sub ? "SUB" : "ADD", ia, ib, exp_result, result);
        end
        if (cout !== exp_cout) begin
            errors++;
            $display("CHECK_FAIL t=%0t mode=%s sig=cout a=%0d b=%0d exp=%0d got=%0d", 
                    $time, sub ? "SUB" : "ADD", ia, ib, exp_cout, cout);
        end
        if (ovf !== exp_ovf) begin
            errors++;
            $display("CHECK_FAIL t=%0t mode=%s sig=ovf a=%0d b=%0d exp=%0d got=%0d", 
                    $time, sub ? "SUB" : "ADD", sa, sb, exp_ovf, ovf);
        end
    endtask

    initial begin
        // 초기화
        errors = 0;

        // a(16) x b(16) x sub(2) = 512가지 조합
        for (int i = 0; i < 2**WIDTH; i++) begin
            for (int j = 0; j < 2**WIDTH; j++) begin
                for (int k = 0; k < 2; k++) begin
                    a = i; b = j; sub = k;
                    #1 check();
                end
            end
        end

        // 종료
        if (errors == 0) $display("[TB] PASS");
        else             $display("[TB] FAIL: errors=%0d", errors);
        $finish;
    end
endmodule
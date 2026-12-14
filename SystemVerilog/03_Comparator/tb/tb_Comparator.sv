module tb_comparator;
    localparam int WIDTH  = 4;

    logic [WIDTH-1:0] a, b;
    logic gt_u, eq_u, lt_u; // unsigned DUT 출력
    logic gt_s, eq_s, lt_s; // signed DUT 출력

    comparator #(.WIDTH(WIDTH), .SIGNED(0)) dut_u (.a(a), .b(b), .gt(gt_u), .eq(eq_u), .lt(lt_u));
    comparator #(.WIDTH(WIDTH), .SIGNED(1)) dut_s (.a(a), .b(b), .gt(gt_s), .eq(eq_s), .lt(lt_s));
    
    int errors;
    
    task automatic check(input bit signed_mode, input logic gt_, eq_, lt_);
        int ia, ib;  // 단순 수학 비교로 만들기 위해 정수형에 넣음.
        if (signed_mode) begin
            ia = $signed(a);
            ib = $signed(b);
        end else begin
            ia = a;
            ib = b;
        end

        if (gt_ !== (ia > ib)) begin
            errors++;
            $display("CHECK_FAIL t=%0t mode=%s sig=gt a=%0d b=%0d exp=%b got=%b", 
                    $time, signed_mode ? "SIGNED" : "UNSIGNED", ia, ib, (ia > ib), gt_);
        end
        if (eq_ !== (ia == ib)) begin
            errors++;
            $display("CHECK_FAIL t=%0t mode=%s sig=eq a=%0d b=%0d exp=%b got=%b", 
                    $time, signed_mode ? "SIGNED" : "UNSIGNED", ia, ib, (ia == ib), eq_);
        end
        if (lt_ !== (ia < ib)) begin
            errors++;
            $display("CHECK_FAIL t=%0t mode=%s sig=lt a=%0d b=%0d exp=%b got=%b", 
                    $time, signed_mode ? "SIGNED" : "UNSIGNED", ia, ib, (ia < ib), lt_);
        end

        if (!$onehot({gt_, eq_, lt_})) begin
            errors++;
            $display("CHECK_FAIL t=%0t mode=%s sig=onehot a=%0d b=%0d gt=%b eq=%b lt=%b",
                    $time, signed_mode ? "SIGNED" : "UNSIGNED", ia, ib, gt_, eq_, lt_);
        end
    endtask

    initial begin
        // 초기화
        errors = 0;

        // a(16) x b(16) = 256가지 조합
        for (int i = 0; i < 2**WIDTH; i++) begin
            for (int j = 0; j < 2**WIDTH; j++) begin
                a = i; b = j;
                #1 check(0, gt_u, eq_u, lt_u);
                   check(1, gt_s, eq_s, lt_s);
            end
        end

        // 종료
        if (errors == 0) $display("[TB] PASS");
        else             $display("[TB] FAIL: errors=%0d", errors);
        $finish;
    end
endmodule
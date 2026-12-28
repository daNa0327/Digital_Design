module tb_rc_adder;
    localparam int WIDTH = 4;

    logic [WIDTH-1:0] a, b;
    logic cin;
    logic [WIDTH-1:0] sum_beh, sum_rca;
    logic cout_beh, cout_rca;

    adder_beh #(.WIDTH(WIDTH)) dut_beh (.sum(sum_beh), .cout(cout_beh), .*);
    rc_adder  #(.WIDTH(WIDTH)) dut_rca (.sum(sum_rca), .cout(cout_rca), .*);

    int errors;

    task automatic check(input string name, input logic [WIDTH-1:0] sum_, input logic cout_);
        int exp;
        exp = a + b + cin;

        if ({cout_, sum_} !== exp) begin
            errors++;
            $display("CHECK_FAIL t=%0t dut=%s a=%0d b=%0d cin=%b exp=%0d got=%0d",
                    $time, name, a, b, cin, exp, {cout_, sum_});
        end
    endtask

    initial begin
        // 초기화
        errors = 0;

        // a(16) x b(16) x cin(2) = 512가지 조합
        for (int i = 0; i < 2**WIDTH; i++) begin
            for (int j = 0; j < 2**WIDTH; j++) begin
                for (int k = 0; k < 2; k++) begin
                    a = i; b = j; cin = k;
                    #1 check("BEH", sum_beh, cout_beh);
                       check("RCA", sum_rca, cout_rca);
                end
            end
        end

        // 종료
        if (errors == 0) $display("[TB] PASS");
        else             $display("[TB] FAIL: errors=%0d", errors);
        $finish;
    end
endmodule
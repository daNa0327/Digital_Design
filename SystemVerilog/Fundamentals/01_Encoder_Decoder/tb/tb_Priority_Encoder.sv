module tb_priority_encoder_4x2;
    logic en;
    logic [3:0] in;

    logic [1:0] out;
    logic valid;

    priority_encoder_4x2 dut (.*);

    int errors;

    function automatic logic [1:0] exp_out(input logic en_, input logic [3:0] in_);
        if (!en_) return 0;
        for (int i = 3; i >= 0; i--) if (in_[i] == 1) return i[1:0];
        return 0;
    endfunction

    function automatic logic exp_valid(input logic en_, input logic [3:0] in_);
        if (!en_) return 0;
        if (in_ != '0) return 1;
        return 0;
    endfunction

    task automatic check();
        if (out !== exp_out(en, in)) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=out in=%b exp=%b got=%b", $time, in, exp_out(en, in), out);
        end
        if (valid !== exp_valid(en, in)) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=valid in=%b exp=%b got=%b", $time, in, exp_valid(en, in), valid);
        end
    endtask

    initial begin
        // 초기화
        errors = 0; en = 0; in = '0; #1; 

        // en(2) × in(16) = 32가지 조합
        for (int e = 0; e < 2; e++) begin
            for (int i = 0; i < 16; i++) begin
                en = e; in = i;
                #1; check();
            end
        end

        // 종료
        if (errors == 0) $display("[TB] PASS");
        else             $display("[TB] FAIL: errors=%0d", errors);
        $finish;
    end
endmodule
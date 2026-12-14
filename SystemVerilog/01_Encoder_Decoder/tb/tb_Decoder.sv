module tb_decoder_2x4;
    logic en;
    logic [1:0] in;
    
    logic [3:0] out;

    decoder_2x4 dut (.*);
    
    int errors;

    function automatic logic [3:0] exp(input logic en_, input logic [1:0] in_);
        return en_ ? (4'b0001 << in_) : 4'b0000;
    endfunction

    task automatic check();
        if (out !== exp(en, in)) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=out in=%b exp=%b got=%b", $time, in, exp(en, in), out);
        end
    endtask

    initial begin
        // 초기화
        errors = 0; en = 0; in = '0; #1; 

        // en(2) × in(4) = 8가지 조합
        for (int e = 0; e < 2; e++) begin
            for (int i = 0; i < 4; i++) begin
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
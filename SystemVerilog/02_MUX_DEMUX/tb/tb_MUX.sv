module tb_mux_nx1;
    localparam int WIDTH = 8;
    localparam int N = 4;

    logic [WIDTH-1:0] in [N];
    logic [$clog2(N)-1:0] sel;
    logic [WIDTH-1:0] out;

    mux_nx1 #(.WIDTH(WIDTH), .N(N)) dut (.*);

    int errors;
    
    function automatic logic [WIDTH-1:0] exp_out();
        for (int k = 0; k < N; k++)
            if (k == sel) return in[k];
        return 'x;
    endfunction

    task automatic check();
        if (out !== exp_out()) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=out sel=%b exp=%b got=%b", $time, sel, exp_out(), out);
        end
    endtask

    initial begin
        // 초기화
        errors = 0;
        
        // N(4) × random(10) = 40가지 조합
        for (int i = 0; i < N; i++) begin
            sel = i;
            for (int j = 0; j < 10; j++) begin
                for (int k = 0; k < N; k++) begin
                    in[k] = $urandom;
                end
                #1 check();
            end
        end

        // 종료
        if (errors == 0) $display("[TB] PASS");
        else             $display("[TB] FAIL: errors=%0d", errors);
        $finish;
    end
endmodule
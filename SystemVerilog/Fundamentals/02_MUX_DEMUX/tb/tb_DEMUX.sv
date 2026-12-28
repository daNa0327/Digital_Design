module tb_demux_1xn;
    localparam int WIDTH = 8;
    localparam int N = 4;

    logic [WIDTH-1:0] in;
    logic [$clog2(N)-1:0] sel;
    logic [WIDTH-1:0] out [N];

    demux_1xn #(.WIDTH(WIDTH), .N(N)) dut (.*);

    int errors;

    function automatic logic [WIDTH-1:0] exp_out(int i);
        return (i == sel) ? in : '0;
    endfunction

    task automatic check();
        for (int i = 0; i < N; i++) begin
            if (out[i] !== exp_out(i)) begin
                errors++;
                $display("CHECK_FAIL t=%0t sig=out[%0d] sel=%b exp=%b got=%b", $time, i, sel, exp_out(i), out[i]);
            end
        end
    endtask
    
    initial begin
        // 초기화
        errors = 0;

        // N(4) × [random(9) + 0(1)] = 40가지 조합
        for (int i = 0; i < N; i++) begin
            sel = i;
            for (int j = 0; j < 9; j++) begin
                in = $urandom_range(1, 2**WIDTH - 1); // 우연히 in이 8'h00인 경우 방지
                #1 check();
            end
            in = '0; // 8'h00일 때도 정상 작동하는지 체크
            #1 check();
        end

        // 종료
        if (errors == 0) $display("[TB] PASS");
        else             $display("[TB] FAIL: errors=%0d", errors);
        $finish;
    end
endmodule
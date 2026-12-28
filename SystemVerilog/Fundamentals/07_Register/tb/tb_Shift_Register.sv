module tb_shift_register;
    localparam int WIDTH = 4;

    logic clk;
    logic rst_n;

    logic en;
    logic sin;

    logic load;
    logic [WIDTH-1:0] pdata;

    logic sout;
    logic [WIDTH-1:0] q;

    shift_register #(.WIDTH(WIDTH)) dut (.*);

    initial clk = 0;
    always #5 clk = ~clk;

    logic [WIDTH-1:0] exp_q;
    logic exp_sout;
    int errors;

    task automatic check();
        if (q !== exp_q) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=q rst_n=%b load=%b en=%b pdata=%b sin=%b exp=%b got=%b",
                    $time, rst_n, load, en, pdata, sin, exp_q, q);
        end
        if (sout !== exp_sout) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=sout rst_n=%b load=%b en=%b pdata=%b sin=%b exp=%b got=%b",
                    $time, rst_n, load, en, pdata, sin, exp_sout, sout);
        end
    endtask

    task automatic step(input logic rst_n_, input logic en_, input logic load_, input logic [WIDTH-1:0] pdata_, input logic sin_);
        @(negedge clk); rst_n = rst_n_; load = load_; en = en_; pdata = pdata_; sin = sin_;
        @(posedge clk); #1;
        exp_q = rst_n ? (load_ ? pdata_ : (en_ ? ((exp_q << 1) | sin_) : exp_q)) : '0;
        exp_sout = exp_q[WIDTH-1];
        check();
    endtask

    initial begin
        // 초기화
        errors = 0;
        rst_n = 0; load = 0; en = 0; pdata = '0; sin = 0;

        // 리셋 → q = 0000
        step(0, 1, 1, 4'hF, 1);

        // SIPO(Serial In, Parallel Out)
        // load=0 en=1 
        // sin = 1, 1, 0, 1 → q = 1101
        step(1, 1, 0, 4'h0, 1);
        step(1, 1, 0, 4'h0, 1);
        step(1, 1, 0, 4'h0, 0);
        step(1, 1, 0, 4'h0, 1);
        step(1, 0, 0, 4'h0, 0);  // load=0 en=0 → 유지

        // PISO(Parallel In, Serial Out)
        // load=1 
        // pdata = 1011 → sout = 1, 0, 1, 1
        step(1, 1, 1, 4'b1011, 0);  // load=1 en=1 → load 우선
        step(1, 1, 0, 4'h0, 0);
        step(1, 1, 0, 4'h0, 0);
        step(1, 1, 0, 4'h0, 0);

        // Random 50회
        repeat (50) step(1, $urandom, $urandom, $urandom, $urandom);
        
        // 종료
        if (errors == 0) $display("[TB] PASS");
        else             $display("[TB] FAIL: errors=%0d", errors);
        $finish;
    end
endmodule
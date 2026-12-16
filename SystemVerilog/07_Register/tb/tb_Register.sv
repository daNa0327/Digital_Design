module tb_register;
    localparam int WIDTH = 4;

    logic clk;
    logic rst_n;
    logic en;
    logic [WIDTH-1:0] d;

    logic [WIDTH-1:0] q;

    register #(.WIDTH(WIDTH)) dut (.*);

    initial clk = 0;
    always #5 clk = ~clk;

    logic [WIDTH-1:0] exp;
    int errors;

    task automatic check();
        if (q !== exp) begin
            errors++;
            $display("CHECK_FAIL t=%0t sig=q rst_n=%b en=%b d=%b exp=%b got=%b",
                    $time, rst_n, en, d, exp, q);
        end
    endtask

    task automatic step(input logic rst_n_, input logic en_, input logic [WIDTH-1:0] d_);
        @(negedge clk); rst_n = rst_n_; en = en_; d = d_; 
        @(posedge clk); #1; 
        exp = rst_n ? (en_ ? d_ : exp) : '0;
        check();
    endtask

    initial begin
        // 초기화
        errors = 0;
        rst_n = 0; en = 0; d = 0; 

        // Direct 7회
        step(0, 1, 4'hA);   // reset → 0  리셋
        step(1, 1, 4'h5);   // en=1  → 5  입력
        step(1, 0, 4'hC);   // en=0  → 5  유지
        step(1, 0, 4'h3);   // en=0  → 5  유지
        step(1, 1, 4'h9);   // en=1  → 9  입력
        step(1, 1, 4'h9);   // en=1  → 9  입력
        step(0, 0, 4'hF);   // reset → 0  리셋

        // Random 50회
        repeat (50) step(1, $urandom, $urandom);

        // 종료
        if (errors == 0) $display("[TB] PASS");
        else             $display("[TB] FAIL: errors=%0d", errors);
        $finish;
    end
endmodule
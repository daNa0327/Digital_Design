module sync_2ff #( // 2단 동기화기
    parameter int WIDTH = 4
)(
    input  logic clk,
    input  logic rst_n,

    input  logic [WIDTH-1:0] d, // 포인터
    output logic [WIDTH-1:0] q  // 동기화된 포인터
);
    // 동기화용 FF니까 최적화하지 말고 가까이 붙여라.
    (* ASYNC_REG = "TRUE" *) logic [WIDTH-1:0] ff1, ff2;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ff1 <= '0;
            ff2 <= '0;
        end else begin
            ff1 <= d;
            ff2 <= ff1;
        end
    end

    assign q = ff2;
endmodule
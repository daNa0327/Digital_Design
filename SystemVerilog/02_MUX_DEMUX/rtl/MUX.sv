module mux_nx1 #(
    parameter int WIDTH = 8,
    parameter int N = 4
)(
    input  logic [WIDTH-1:0] in [N],  // 8비트 데이터 4개
    input  logic [$clog2(N)-1:0] sel, // 몇번째 데이터를 고를지
    output logic [WIDTH-1:0] out      // 8비트 데이터 1개
);
    always_comb begin
        out = in[sel];
    end

endmodule
module demux_1xn #(
    parameter int WIDTH = 8,
    parameter int N = 4
)(
    input  logic [WIDTH-1:0] in,
    input  logic [$clog2(N)-1:0] sel,
    output logic [WIDTH-1:0] out [N]
);
    always_comb begin
        out = '{default: '0};
        out[sel] = in;
    end
endmodule
module comparator #(
    parameter int WIDTH  = 4,
    parameter bit SIGNED = 0 // 0: unsigned 비교, 1: signed 비교
)(
    input  logic [WIDTH-1:0] a, b,
    output logic gt, eq, lt
);
    always_comb begin
        if (SIGNED) begin
            gt = $signed(a)  > $signed(b);
            eq = $signed(a) == $signed(b);
            lt = $signed(a)  < $signed(b);
        end else begin
            gt = a  > b;
            eq = a == b;
            lt = a  < b;
        end
    end
endmodule
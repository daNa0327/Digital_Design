module rc_adder #(
    parameter int WIDTH = 4
)(
    input  logic [WIDTH-1:0] a, b,
    input  logic cin,
    output logic [WIDTH-1:0] sum,
    output logic cout
);
    logic [WIDTH:0] c; // carry 사슬
    
    assign c[0] = cin;

    // generate for로 full_adder를 WIDTH개 연결
    for (genvar i = 0; i < WIDTH; i++) begin : gen_fa
        full_adder u_fa (.a(a[i]), .b(b[i]), .cin(c[i]),
                         .sum(sum[i]), .cout(c[i+1]));
    end

    assign cout = c[WIDTH];

endmodule
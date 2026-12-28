module addsub #(
    parameter int WIDTH = 4
)(
    input  logic [WIDTH-1:0] a, b,
    input  logic sub,  // 0: 덧셈, 1: 뺄셈
    output logic [WIDTH-1:0] result,
    output logic cout,
    output logic ovf
);  
    logic [WIDTH-1:0] b_in;

    assign b_in = sub ? ~b : b;

    rc_adder #(.WIDTH(WIDTH)) rca (.b(b_in), .cin(sub), .sum(result), .*);

    // 덧셈: 부호가 같은 두 수를 더했는데, 결과의 부호가 그 둘과 다르면 overflow
    // 뺄셈: 부호가 다른 두 수를 뺐는데, 결과의 부호가 a와 다르면 overflow
    assign ovf = (a[WIDTH-1] == b_in[WIDTH-1]) & (result[WIDTH-1] != a[WIDTH-1]);
endmodule
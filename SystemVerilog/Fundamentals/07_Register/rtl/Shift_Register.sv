module shift_register #( 
    parameter int WIDTH = 4
)(
    input  logic clk,
    input  logic rst_n,

    input  logic en,
    input  logic sin, 

    input  logic load,
    input  logic [WIDTH-1:0] pdata, 

    output logic sout,
    output logic [WIDTH-1:0] q
);
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) q <= '0;
        // load = 1인 클럭에 q 전체를 한 번에 덮어씀.
        else if (load) q <= pdata;
        // en = 1인 클럭마다 맨 아래에 1비트씩 들어오고, 나머지는 한 칸씩 밀림.
        else if (en)   q <= {q[WIDTH-2:0], sin};
    end
    assign sout = q[WIDTH-1]; 
endmodule
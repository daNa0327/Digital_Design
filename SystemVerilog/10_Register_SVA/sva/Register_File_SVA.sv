module register_file_sva #(
    parameter int WIDTH = 8,
    parameter int DEPTH = 4
)(
    input logic clk,
    input logic rst_n,

    input logic [$clog2(DEPTH)-1:0] raddr1,
    input logic [$clog2(DEPTH)-1:0] raddr2,
    input logic [WIDTH-1:0] rdata1,
    input logic [WIDTH-1:0] rdata2,

    input logic we,
    input logic [$clog2(DEPTH)-1:0] waddr,
    input logic [WIDTH-1:0] wdata
);  
    // 1. 읽기 주소가 0이면 읽은 값은 항상 0이다
    p_x0_read1: assert property (@(posedge clk) disable iff (!rst_n) !raddr1 |-> !rdata1) 
        else $error("rdata1 not zero when raddr1 == 0");
    p_x0_read2: assert property (@(posedge clk) disable iff (!rst_n) !raddr2 |-> !rdata2) 
        else $error("rdata2 not zero when raddr2 == 0");

    // 2. 0이 아닌 주소에 쓰고, 다음 클럭에 같은 주소를 읽으면 쓴 값이 나온다
    sequence s_write; we && (waddr != 0); endsequence

    p_write_read1: assert property (@(posedge clk) disable iff (!rst_n) s_write |=> ((raddr1 == $past(waddr)) |-> (rdata1 == $past(wdata)))) 
        else $error("rdata1 != last wdata after write");
    p_write_read2: assert property (@(posedge clk) disable iff (!rst_n) s_write |=> ((raddr2 == $past(waddr)) |-> (rdata2 == $past(wdata)))) 
        else $error("rdata2 != last wdata after write");

    // 3. 쓰기가 없고 읽기 주소가 그대로면 읽은 값도 그대로다
    property p_hold1; @(posedge clk) disable iff (!rst_n) (!$past(we) && $stable(raddr1)) |-> $stable(rdata1); endproperty
    property p_hold2; @(posedge clk) disable iff (!rst_n) (!$past(we) && $stable(raddr2)) |-> $stable(rdata2); endproperty

    a_hold1: assert property (p_hold1)
        else $error("rdata1 changed without write");
    a_hold2: assert property (p_hold2)
        else $error("rdata2 changed without write");
endmodule

bind register_file register_file_sva #(.WIDTH(WIDTH), .DEPTH(DEPTH)) u_sva (.*);
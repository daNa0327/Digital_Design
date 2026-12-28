interface rf_if #(
    parameter int WIDTH = 8,
    parameter int DEPTH = 4
)(
    input logic clk
);
    logic rst_n, we;

    logic [$clog2(DEPTH)-1:0] raddr1, raddr2, waddr;
    logic [WIDTH-1:0]         rdata1, rdata2, wdata;

    // dut/tb 방향 선언
    modport dut (input clk, rst_n, we, waddr, wdata, raddr1, raddr2, output rdata1, rdata2);
    modport tb  (output rst_n, we, waddr, wdata, raddr1, raddr2, input clk, rdata1, rdata2);
    
    clocking cb @(posedge clk);
        default input #1step output #2; // 엣지 직전 값 읽기 / 엣지 2ns 뒤에 값 넣기
        output rst_n, we, waddr, wdata, raddr1, raddr2;   // TB가 넣는 신호
        input  rdata1, rdata2;   // TB가 읽는 신호
    endclocking
endinterface

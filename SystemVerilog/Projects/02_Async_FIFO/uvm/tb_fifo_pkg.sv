module tb_fifo_pkg;
    import uvm_pkg::*;
    import fifo_pkg::*;

    logic wr_clk = 0;
    logic rd_clk = 0;
    always #5 wr_clk = ~wr_clk;
    always #7 rd_clk = ~rd_clk;

    fifo_if vif (wr_clk, rd_clk);

    async_fifo #(.WIDTH(WIDTH), .DEPTH(DEPTH)) dut (
        .wr_clk(wr_clk),
        .rd_clk(rd_clk),
        .wr_rst_n(vif.wr_rst_n),
        .rd_rst_n(vif.rd_rst_n),
        .wr_en(vif.wr_en),
        .rd_en(vif.rd_en),
        .wr_data(vif.wr_data),
        .rd_data(vif.rd_data),
        .full(vif.full),
        .empty(vif.empty)
    );

    // reset
    initial begin
        vif.wr_rst_n = 0; vif.rd_rst_n = 0;
        repeat (2) @(negedge wr_clk); vif.wr_rst_n = 1;
        repeat (2) @(negedge rd_clk); vif.rd_rst_n = 1;
    end

    // UVM
    initial begin
        uvm_config_db#(virtual fifo_if)::set(null, "*", "vif", vif);
        run_test("fifo_test");
    end
endmodule
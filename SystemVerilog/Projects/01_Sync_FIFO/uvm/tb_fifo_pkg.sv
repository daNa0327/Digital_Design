module tb_fifo_pkg;
    import uvm_pkg::*;
    import fifo_pkg::*;

    logic clk = 0;
    always #5 clk = ~clk;

    fifo_if vif (clk);

    sync_fifo #(.WIDTH(WIDTH), .DEPTH(DEPTH)) dut (
        .clk(clk),
        .rst_n(vif.rst_n),
        .wr_en(vif.wr_en),
        .rd_en(vif.rd_en),
        .wr_data(vif.wr_data),
        .rd_data(vif.rd_data),
        .full(vif.full),
        .empty(vif.empty)
    );

    // reset
    initial begin
        vif.rst_n = 0;
        repeat (2) @(negedge clk);
        vif.rst_n = 1;
    end

    // UVM
    initial begin
        uvm_config_db#(virtual fifo_if)::set(null, "*", "vif", vif);
        run_test("fifo_test");
    end
endmodule
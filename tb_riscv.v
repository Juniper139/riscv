`timescale 1ns / 1ps
module tb_riscv;

reg clk, rst;

riscv_top uut (.clk(clk), .rst(rst));

always #5 clk = ~clk;

initial begin
    clk = 0;
    rst = 1;
    #20;
    rst = 0;
    #500;
    $finish;
end

initial begin
    $dumpfile("riscv.vcd");
    $dumpvars(0, tb_riscv);
end

endmodule
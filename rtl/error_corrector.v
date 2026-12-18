`timescale 1ns/1ps

module error_corrector (
    input  wire [31:0] d_rx,
    input  wire [31:0] err_mask,
    output wire [31:0] d_correct
);

    assign d_correct = d_rx ^ err_mask;

endmodule

`timescale 1ns/1ps

module syndrome_calc (

    input  wire [19:0] h_rx,
    input  wire [15:0] v_rx,

    input  wire [19:0] h_stored,
    input  wire [15:0] v_stored,

    output wire [19:0] dH,
    output wire [15:0] S
);

    assign dH[4:0]   = h_rx[4:0]   - h_stored[4:0];
    assign dH[9:5]   = h_rx[9:5]   - h_stored[9:5];
    assign dH[14:10] = h_rx[14:10] - h_stored[14:10];
    assign dH[19:15] = h_rx[19:15] - h_stored[19:15];

    assign S = v_rx ^ v_stored;

endmodule

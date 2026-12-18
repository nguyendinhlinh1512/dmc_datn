`timescale 1ns/1ps

module dmc_decoder_top #(
    parameter LOCATOR_MODE = 1,
    parameter REPORT_EN    = 1
) (
    input  wire [31:0] d_in,
    input  wire [19:0] h_in,
    input  wire [15:0] v_in,
    output wire [31:0] d_out,
    output wire        error,
    output wire        uncorr,
    output wire [67:0] loc68,
    output wire [6:0]  loc_cnt,
    output wire [6:0]  loc_first,
    output wire        loc_valid
);

    wire [19:0] h_rx;
    wire [15:0] v_rx;
    dmc_encoder u_enc (
        .d_wr  (32'd0),
        .d_rd  (d_in),
        .en    (1'b1),
        .h_out (h_rx),
        .v_out (v_rx)
    );

    dmc_decoder #(
        .LOCATOR_MODE (LOCATOR_MODE),
        .REPORT_EN    (REPORT_EN)
    ) u_dec (
        .d_in      (d_in),
        .h_in      (h_in),
        .v_in      (v_in),
        .h_rx      (h_rx),
        .v_rx      (v_rx),
        .d_out     (d_out),
        .error     (error),
        .uncorr    (uncorr),
        .loc68     (loc68),
        .loc_cnt   (loc_cnt),
        .loc_first (loc_first),
        .loc_valid (loc_valid)
    );

endmodule

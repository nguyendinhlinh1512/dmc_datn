`timescale 1ns/1ps

module dmc_decoder #(
    parameter LOCATOR_MODE = 1,
    parameter REPORT_EN    = 1
) (
    input  wire [31:0] d_in,
    input  wire [19:0] h_in,
    input  wire [15:0] v_in,
    input  wire [19:0] h_rx,
    input  wire [15:0] v_rx,

    output wire [31:0] d_out,
    output wire        error,
    output wire        uncorr,
    output wire [67:0] loc68,
    output wire [6:0]  loc_cnt,
    output wire [6:0]  loc_first,
    output wire        loc_valid
);

    wire [19:0] dH;
    wire [15:0] S;
    syndrome_calc u_synd (
        .h_rx     (h_rx),
        .v_rx     (v_rx),
        .h_stored (h_in),
        .v_stored (v_in),
        .dH       (dH),
        .S        (S)
    );

    wire [31:0] err_mask;
    error_locator #(.LOCATOR_MODE(LOCATOR_MODE)) u_loc (
        .d_rx     (d_in),
        .dH       (dH),
        .S        (S),
        .h_stored (h_in),
        .err_mask (err_mask),
        .pair_err (),
        .pair_unc (),
        .error    (error),
        .uncorr   (uncorr)
    );

    error_corrector u_corr (
        .d_rx      (d_in),
        .err_mask  (err_mask),
        .d_correct (d_out)
    );

    generate
        if (REPORT_EN != 0) begin : g_rep
            error_report u_rep (
                .d_rx      (d_in),
                .d_correct (d_out),
                .h_stored  (h_in),
                .v_stored  (v_in),
                .uncorr    (uncorr),
                .loc68     (loc68),
                .loc_cnt   (loc_cnt),
                .loc_first (loc_first),
                .loc_valid (loc_valid)
            );
        end else begin : g_norep
            assign loc68     = 68'd0;
            assign loc_cnt   = 7'd0;
            assign loc_first = 7'd127;
            assign loc_valid = 1'b0;
        end
    endgenerate

endmodule

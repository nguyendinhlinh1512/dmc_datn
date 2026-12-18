`timescale 1ns/1ps

module codec_fmax_top #(
    parameter ECC_TYPE     = 0,
    parameter LOCATOR_MODE = 1
) (
    input  wire clk,
    input  wire sin,
    output reg  sout
);

    reg [67:0] sr;
    always @(posedge clk) sr <= {sr[66:0], sin};

    wire [31:0] d = sr[31:0];
    wire [35:0] p = sr[67:32];

    reg [35:0] q_par;
    reg [31:0] q_d;
    reg        q_err, q_unc;

    generate
        if (ECC_TYPE == 0) begin : g_dmc
            wire [19:0] eh, rh;
            wire [15:0] ev, rv;
            wire [31:0] dd;
            wire        de, du;

            dmc_encoder u_enc_w (
                .d_wr (d), .d_rd (32'd0), .en (1'b0), .h_out (eh), .v_out (ev)
            );

            dmc_encoder u_enc_r (
                .d_wr (32'd0), .d_rd (d), .en (1'b1), .h_out (rh), .v_out (rv)
            );
            dmc_decoder #(
                .LOCATOR_MODE (LOCATOR_MODE),
                .REPORT_EN    (0)
            ) u_dec (
                .d_in      (d),
                .h_in      (p[35:16]),
                .v_in      (p[15:0]),
                .h_rx      (rh),
                .v_rx      (rv),
                .d_out     (dd),
                .error     (de),
                .uncorr    (du),
                .loc68     (),
                .loc_cnt   (),
                .loc_first (),
                .loc_valid ()
            );

            always @(posedge clk) begin
                q_par <= {eh, ev};
                q_d   <= dd;
                q_err <= de;
                q_unc <= du;
            end
        end else begin : g_ham
            wire [6:0]  ep, rp;
            wire [31:0] dd;
            wire        de, du;

            hamming_enc u_enc_w (
                .d_wr (d), .d_rd (32'd0), .en (1'b0), .p_out (ep)
            );
            hamming_enc u_enc_r (
                .d_wr (32'd0), .d_rd (d), .en (1'b1), .p_out (rp)
            );
            hamming_dec #(
                .REPORT_EN (0)
            ) u_dec (
                .d_in      (d),
                .p_in      (p[6:0]),
                .p_rx      (rp),
                .d_out     (dd),
                .error     (de),
                .uncorr    (du),
                .loc68     (),
                .loc_cnt   (),
                .loc_first (),
                .loc_valid ()
            );

            always @(posedge clk) begin
                q_par <= {29'd0, ep};
                q_d   <= dd;
                q_err <= de;
                q_unc <= du;
            end
        end
    endgenerate

    always @(posedge clk) sout <= ^{q_par, q_d, q_err, q_unc};

endmodule

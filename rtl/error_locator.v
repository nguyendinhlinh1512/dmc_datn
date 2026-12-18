`timescale 1ns/1ps

module error_locator #(
    parameter LOCATOR_MODE = 1
) (
    input  wire [31:0] d_rx,
    input  wire [19:0] dH,
    input  wire [15:0] S,
    input  wire [19:0] h_stored,

    output wire [31:0] err_mask,
    output wire [3:0]  pair_err,
    output wire [3:0]  pair_unc,
    output wire        error,
    output wire        uncorr
);

    wire [3:0]   err;
    wire [127:0] mask_p;

    genvar p;
    generate
        for (p = 0; p < 4; p = p + 1) begin : g_pair
            localparam integer A  = (p < 2) ? p : p + 2;
            localparam integer B  = A + 2;
            localparam integer CA = A % 4;
            localparam integer CB = B % 4;
            localparam integer Q  = p ^ 2;

            wire [3:0]  sA  = S[4*CA +: 4];
            wire [3:0]  sB  = S[4*CB +: 4];
            wire [31:0] mA  = {28'd0, sA} << (4*A);
            wire [31:0] mB  = {28'd0, sB} << (4*B);
            wire [31:0] mAB = mA | mB;

            assign err[p] = |dH[5*p +: 5];

            if (LOCATOR_MODE == 0) begin : g_paper

                assign mask_p[32*p +: 32] = err[p] ? mAB : 32'd0;
                assign pair_unc[p]        = 1'b0;
            end else begin : g_verify

                wire [4:0] hs = h_stored[5*p +: 5];
                wire [3:0] dA = d_rx[4*A +: 4];
                wire [3:0] dB = d_rx[4*B +: 4];

                wire ok_ab  = (({1'b0, dA ^ sA}) + ({1'b0, dB ^ sB})) == hs;
                wire ok_a   = (({1'b0, dA ^ sA}) + ({1'b0, dB}))      == hs;
                wire ok_b   = (({1'b0, dA})      + ({1'b0, dB ^ sB})) == hs;
                wire ok_any = ok_ab | ok_a | ok_b;

                wire amb = ok_a & ok_b & ((|sA) | (|sB));

                wire h_only = ~(|sA) & ~(|sB) & ~err[Q];

                wire [31:0] sel = ok_ab ? mAB :
                                  ok_a  ? mA  :
                                  ok_b  ? mB  : 32'd0;

                assign mask_p[32*p +: 32] = (err[p] & ~amb) ? sel : 32'd0;

                wire sum_hide = ~err[p] & ok_ab
                              & (|sA) & (|sB) & ~err[Q];

                assign pair_unc[p] = (err[p] & (amb | (~ok_any & ~h_only))) | sum_hide;
            end
        end
    endgenerate

    assign err_mask = mask_p[31:0] | mask_p[63:32] | mask_p[95:64] | mask_p[127:96];

    assign pair_err = err;
    assign error    = (|err) | (|S);
    assign uncorr   = |pair_unc;

endmodule

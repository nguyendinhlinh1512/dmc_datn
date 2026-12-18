`timescale 1ns/1ps

module error_report (
    input  wire [31:0] d_rx,
    input  wire [31:0] d_correct,
    input  wire [19:0] h_stored,
    input  wire [15:0] v_stored,
    input  wire        uncorr,

    output wire [67:0] loc68,
    output wire [6:0]  loc_cnt,
    output wire [6:0]  loc_first,
    output wire        loc_valid
);

    wire [19:0] h_chk;
    wire [15:0] v_chk;
    dmc_encoder u_enc_chk (
        .d_wr  (d_correct),
        .d_rd  (32'd0),
        .en    (1'b0),
        .h_out (h_chk),
        .v_out (v_chk)
    );

    assign loc68 = { v_chk ^ v_stored,
                     h_chk ^ h_stored,
                     d_rx  ^ d_correct };

    function [6:0] popcnt68;
        input [67:0] x;
        integer i;
        begin
            popcnt68 = 7'd0;
            for (i = 0; i < 68; i = i + 1)
                popcnt68 = popcnt68 + {6'd0, x[i]};
        end
    endfunction

    function [6:0] first_one68;
        input [67:0] x;
        integer i;
        begin
            first_one68 = 7'd127;
            for (i = 67; i >= 0; i = i - 1)
                if (x[i]) first_one68 = i;
        end
    endfunction

    assign loc_cnt   = popcnt68(loc68);
    assign loc_first = first_one68(loc68);
    assign loc_valid = ~uncorr;

endmodule

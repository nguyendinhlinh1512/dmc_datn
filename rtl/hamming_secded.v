`timescale 1ns/1ps

module hamming_enc (
    input  wire [31:0] d_wr,
    input  wire [31:0] d_rd,
    input  wire        en,
    output wire [6:0]  p_out
);
    localparam [31:0] M1 = 32'h56AAAD5B;
    localparam [31:0] M2 = 32'h9B33366D;
    localparam [31:0] M3 = 32'hE3C3C78E;
    localparam [31:0] M4 = 32'h03FC07F0;
    localparam [31:0] M5 = 32'h03FFF800;
    localparam [31:0] M6 = 32'hFC000000;

    wire [31:0] d = en ? d_rd : d_wr;
    wire [6:1]  p = {^(d & M6), ^(d & M5), ^(d & M4), ^(d & M3), ^(d & M2), ^(d & M1)};

    assign p_out = {p, (^d) ^ (^p)};

endmodule

module hamming_dec #(
    parameter REPORT_EN = 1
) (
    input  wire [31:0] d_in,
    input  wire [6:0]  p_in,
    input  wire [6:0]  p_rx,

    output wire [31:0] d_out,
    output wire        error,
    output wire        uncorr,
    output wire [67:0] loc68,
    output wire [6:0]  loc_cnt,
    output wire [6:0]  loc_first,
    output wire        loc_valid
);

    wire [6:0] diff = p_rx ^ p_in;
    wire [5:0] s    = diff[6:1];
    wire       g    = diff[0] ^ (^s);

    reg [31:0] flip;
    reg [4:0]  didx;
    reg        s_data;
    always @* begin
        flip   = 32'd0;
        didx   = 5'd0;
        s_data = 1'b1;
        case (s)
                6'd3 : begin flip[ 0] = 1'b1; didx = 5'd0; end
                6'd5 : begin flip[ 1] = 1'b1; didx = 5'd1; end
                6'd6 : begin flip[ 2] = 1'b1; didx = 5'd2; end
                6'd7 : begin flip[ 3] = 1'b1; didx = 5'd3; end
                6'd9 : begin flip[ 4] = 1'b1; didx = 5'd4; end
                6'd10: begin flip[ 5] = 1'b1; didx = 5'd5; end
                6'd11: begin flip[ 6] = 1'b1; didx = 5'd6; end
                6'd12: begin flip[ 7] = 1'b1; didx = 5'd7; end
                6'd13: begin flip[ 8] = 1'b1; didx = 5'd8; end
                6'd14: begin flip[ 9] = 1'b1; didx = 5'd9; end
                6'd15: begin flip[10] = 1'b1; didx = 5'd10; end
                6'd17: begin flip[11] = 1'b1; didx = 5'd11; end
                6'd18: begin flip[12] = 1'b1; didx = 5'd12; end
                6'd19: begin flip[13] = 1'b1; didx = 5'd13; end
                6'd20: begin flip[14] = 1'b1; didx = 5'd14; end
                6'd21: begin flip[15] = 1'b1; didx = 5'd15; end
                6'd22: begin flip[16] = 1'b1; didx = 5'd16; end
                6'd23: begin flip[17] = 1'b1; didx = 5'd17; end
                6'd24: begin flip[18] = 1'b1; didx = 5'd18; end
                6'd25: begin flip[19] = 1'b1; didx = 5'd19; end
                6'd26: begin flip[20] = 1'b1; didx = 5'd20; end
                6'd27: begin flip[21] = 1'b1; didx = 5'd21; end
                6'd28: begin flip[22] = 1'b1; didx = 5'd22; end
                6'd29: begin flip[23] = 1'b1; didx = 5'd23; end
                6'd30: begin flip[24] = 1'b1; didx = 5'd24; end
                6'd31: begin flip[25] = 1'b1; didx = 5'd25; end
                6'd33: begin flip[26] = 1'b1; didx = 5'd26; end
                6'd34: begin flip[27] = 1'b1; didx = 5'd27; end
                6'd35: begin flip[28] = 1'b1; didx = 5'd28; end
                6'd36: begin flip[29] = 1'b1; didx = 5'd29; end
                6'd37: begin flip[30] = 1'b1; didx = 5'd30; end
                6'd38: begin flip[31] = 1'b1; didx = 5'd31; end
            default: s_data = 1'b0;
        endcase
    end

    wire s_par   = (s == 6'd0) | (s == 6'd1) | (s == 6'd2) | (s == 6'd4) |
                   (s == 6'd8) | (s == 6'd16) | (s == 6'd32);
    wire single  = g & (s_data | s_par);

    assign error  = (s != 6'd0) | g;
    assign uncorr = error & ~single;
    assign d_out  = d_in ^ (single ? flip : 32'd0);

    generate
        if (REPORT_EN) begin : g_rep
            reg [6:0] pflip;
            always @* begin
                pflip = 7'd0;
                if (single & s_par) begin
                    case (s)
                        6'd0:  pflip[0] = 1'b1;
                        6'd1:  pflip[1] = 1'b1;
                        6'd2:  pflip[2] = 1'b1;
                        6'd4:  pflip[3] = 1'b1;
                        6'd8:  pflip[4] = 1'b1;
                        6'd16: pflip[5] = 1'b1;
                        default: pflip[6] = 1'b1;
                    endcase
                end
            end
            wire [38:0] l = {pflip, single ? flip : 32'd0};
            assign loc68     = {29'd0, l};
            assign loc_cnt   = {6'd0, |l};
            wire [6:0] pidx = (s == 6'd0) ? 7'd32 : (s == 6'd1) ? 7'd33 : (s == 6'd2) ? 7'd34 :
                              (s == 6'd4) ? 7'd35 : (s == 6'd8) ? 7'd36 :
                              (s == 6'd16) ? 7'd37 : 7'd38;
            assign loc_first = ~single ? 7'd127 : s_data ? {2'd0, didx} : pidx;
            assign loc_valid = ~uncorr;
        end else begin : g_norep
            assign loc68 = 68'd0;  assign loc_cnt = 7'd0;
            assign loc_first = 7'd127;  assign loc_valid = 1'b0;
        end
    endgenerate

endmodule

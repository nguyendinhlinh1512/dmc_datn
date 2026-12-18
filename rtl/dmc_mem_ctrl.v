`timescale 1ns/1ps

module dmc_mem_ctrl #(
    parameter ECC_TYPE     = 0,
    parameter LOCATOR_MODE = 1,
    parameter REPORT_EN    = 1,
    parameter SCRUB_RST    = 1'b1,
    parameter ERRRESP_RST  = 1'b1
) (
    input  wire        HCLK,
    input  wire        HRESETn,
    input  wire        HSEL,
    input  wire [31:0] HADDR,
    input  wire        HWRITE,
    input  wire [1:0]  HTRANS,
    input  wire [2:0]  HSIZE,
    input  wire [31:0] HWDATA,
    input  wire        HREADY,
    output reg  [31:0] HRDATA,
    output reg         HREADYOUT,
    output reg         HRESP,

    output wire        dbg_error,
    output wire        dbg_uncorr
);

    localparam [3:0] R_STATUS  = 4'd0, R_CTRL  = 4'd1, R_LOC0  = 4'd2,
                     R_LOC1    = 4'd3, R_LOC2  = 4'd4, R_RAW   = 4'd5,
                     R_INJD    = 4'd6, R_INJH  = 4'd7, R_INJV  = 4'd8,
                     R_INJGO   = 4'd9;

    localparam [2:0] PH_FIRST = 3'd0,
                     PH_DEC   = 3'd1,
                     PH_SCRUB = 3'd2,
                     PH_ERR2  = 3'd3,
                     PH_INJ2  = 3'd4,
                     PH_FIX   = 3'd5;

    localparam PW = (ECC_TYPE == 0) ? 36 : (ECC_TYPE == 1) ? 7 : 1;

    reg [31:0]   ram_d [0:511];
    reg [PW-1:0] ram_p [0:511];

    reg        dp_valid, dp_write, dp_reg, dp_bad;
    reg [8:0]  dp_addr;
    reg [3:0]  dp_idx;
    reg [2:0]  ph, ph_next;

    wire a_out = (HADDR[31:13] != 19'd0) |
                 (~HADDR[12] & HADDR[11]) |
                 ( HADDR[12] & ((HADDR[11:6] != 6'd0) | (HADDR[5:2] > R_INJGO)));
    wire a_bad = (HSIZE != 3'b010) | (HADDR[1:0] != 2'b00) | a_out;

    always @(posedge HCLK or negedge HRESETn) begin
        if (!HRESETn) begin
            dp_valid <= 1'b0;  dp_write <= 1'b0;  dp_reg <= 1'b0;
            dp_bad   <= 1'b0;  dp_addr  <= 9'd0;  dp_idx <= 4'd0;
            ph       <= PH_FIRST;
        end else if (HREADY) begin
            dp_valid <= HSEL & HTRANS[1];
            dp_write <= HWRITE;
            dp_reg   <= HADDR[12];
            dp_bad   <= a_bad;
            dp_addr  <= HADDR[10:2];
            dp_idx   <= HADDR[5:2];
            ph       <= PH_FIRST;
        end else begin
            ph       <= ph_next;
        end
    end

    wire ram_rd = dp_valid & ~dp_bad & ~dp_write & ~dp_reg;
    wire ram_wr = dp_valid & ~dp_bad &  dp_write & ~dp_reg;
    wire reg_rd = dp_valid & ~dp_bad & ~dp_write &  dp_reg;
    wire reg_wr = dp_valid & ~dp_bad &  dp_write &  dp_reg;
    wire inj_go = reg_wr & (dp_idx == R_INJGO);

    reg        scrub_en, err_resp_en;
    reg [31:0] inj_d;
    reg [19:0] inj_h;
    reg [15:0] inj_v;
    reg [8:0]  inj_addr;

    reg        err_sticky, unc_sticky, last_err, last_unc, last_lvalid;
    reg [7:0]  corr_cnt, unc_cnt;
    reg [PW-1:0] last_p;
    reg [31:0] last_raw;
    reg [31:0] out_data;

    reg [31:0]   rd_d;
    reg [PW-1:0] rd_p;
    wire         rd_en   = (ram_rd | inj_go) & (ph == PH_FIRST);
    wire [8:0]   rd_addr = inj_go ? HWDATA[8:0] : dp_addr;

    always @(posedge HCLK) begin
        if (rd_en) begin
            rd_d <= ram_d[rd_addr];
            rd_p <= ram_p[rd_addr];
        end
    end

    wire wr_norm  = ram_wr & (ph == PH_FIRST);
    wire wr_scrub = ram_rd & (ph == PH_SCRUB);
    wire wr_inj   = inj_go & (ph == PH_INJ2);

    wire          enc_en   = ram_rd & (ph == PH_DEC);
    wire [31:0]   enc_wdat = wr_scrub ? out_data : HWDATA;
    wire [PW-1:0] enc_par;
    wire [PW-1:0] inj_par;
    wire          syn0;

    wire [31:0] dec_dout;
    wire        dec_err, dec_unc, dec_lvalid;
    wire [67:0] dec_loc;
    wire [6:0]  dec_lcnt, dec_lfirst;

    generate
        if (ECC_TYPE == 0) begin : g_dmc
            wire [19:0] enc_h;
            wire [15:0] enc_v;

            dmc_encoder u_enc (
                .d_wr  (enc_wdat),
                .d_rd  (rd_d),
                .en    (enc_en),
                .h_out (enc_h),
                .v_out (enc_v)
            );
            assign enc_par = {enc_h, enc_v};
            assign inj_par = {inj_h, inj_v};
            assign syn0    = ({enc_h, enc_v} == rd_p);

            dmc_decoder #(
                .LOCATOR_MODE (LOCATOR_MODE),
                .REPORT_EN    (REPORT_EN)
            ) u_dec (
                .d_in      (rd_d),
                .h_in      (rd_p[35:16]),
                .v_in      (rd_p[15:0]),
                .h_rx      (enc_h),
                .v_rx      (enc_v),
                .d_out     (dec_dout),
                .error     (dec_err),
                .uncorr    (dec_unc),
                .loc68     (dec_loc),
                .loc_cnt   (dec_lcnt),
                .loc_first (dec_lfirst),
                .loc_valid (dec_lvalid)
            );
        end else if (ECC_TYPE == 1) begin : g_ham
            wire [6:0] ham_p;

            hamming_enc u_enc (
                .d_wr  (enc_wdat),
                .d_rd  (rd_d),
                .en    (enc_en),
                .p_out (ham_p)
            );
            assign enc_par = ham_p;
            assign inj_par = inj_h[6:0];
            assign syn0    = (ham_p == rd_p);

            hamming_dec #(
                .REPORT_EN (REPORT_EN)
            ) u_dec (
                .d_in      (rd_d),
                .p_in      (rd_p),
                .p_rx      (ham_p),
                .d_out     (dec_dout),
                .error     (dec_err),
                .uncorr    (dec_unc),
                .loc68     (dec_loc),
                .loc_cnt   (dec_lcnt),
                .loc_first (dec_lfirst),
                .loc_valid (dec_lvalid)
            );
        end else begin : g_none
            assign enc_par    = 1'b0;
            assign inj_par    = 1'b0;
            assign syn0       = 1'b1;
            assign dec_dout   = rd_d;
            assign dec_err    = 1'b0;
            assign dec_unc    = 1'b0;
            assign dec_loc    = 68'd0;
            assign dec_lcnt   = 7'd0;
            assign dec_lfirst = 7'd127;
            assign dec_lvalid = 1'b0;
        end
    endgenerate

    wire in_dec     = ram_rd & (ph == PH_DEC);

    wire in_fix     = ram_rd & (ph == PH_FIX);
    wire fix_resp   = last_unc & err_resp_en;
    wire fix_scrub  = scrub_en & last_err & ~last_unc;

    wire          we    = wr_norm | wr_scrub | wr_inj;
    wire [8:0]    waddr = wr_inj ? inj_addr : dp_addr;
    wire [31:0]   wdat  = wr_inj   ? (rd_d ^ inj_d) :
                          wr_scrub ? out_data       : HWDATA;
    wire [PW-1:0] wpar  = wr_inj ? (rd_p ^ inj_par) : enc_par;

    always @(posedge HCLK) begin
        if (we) begin
            ram_d[waddr] <= wdat;
            ram_p[waddr] <= wpar;
        end
    end

    always @* begin
        HREADYOUT = 1'b1;
        HRESP     = 1'b0;
        ph_next   = ph;
        if (dp_valid) begin
            if (dp_bad) begin

                if (ph == PH_FIRST) begin
                    HREADYOUT = 1'b0;  HRESP = 1'b1;  ph_next = PH_ERR2;
                end else begin
                    HREADYOUT = 1'b1;  HRESP = 1'b1;
                end
            end else if (ram_rd) begin
                case (ph)
                    PH_FIRST: begin
                        HREADYOUT = 1'b0;  ph_next = PH_DEC;
                    end
                    PH_DEC: begin
                        if (syn0) HREADYOUT = 1'b1;
                        else begin
                            HREADYOUT = 1'b0;  ph_next = PH_FIX;
                        end
                    end
                    PH_FIX: begin
                        if (fix_resp) begin
                            HREADYOUT = 1'b0;  HRESP = 1'b1;  ph_next = PH_ERR2;
                        end else if (fix_scrub) begin
                            HREADYOUT = 1'b0;  ph_next = PH_SCRUB;
                        end else begin
                            HREADYOUT = 1'b1;
                        end
                    end
                    PH_SCRUB: HREADYOUT = 1'b1;
                    PH_ERR2: begin
                        HREADYOUT = 1'b1;  HRESP = 1'b1;
                    end
                    default:  HREADYOUT = 1'b1;
                endcase
            end else if (inj_go) begin
                if (ph == PH_FIRST) begin
                    HREADYOUT = 1'b0;  ph_next = PH_INJ2;
                end else begin
                    HREADYOUT = 1'b1;
                end
            end
        end
    end

    always @(posedge HCLK or negedge HRESETn) begin
        if (!HRESETn) begin
            scrub_en    <= SCRUB_RST;
            err_resp_en <= ERRRESP_RST;
            inj_d <= 32'd0;  inj_h <= 20'd0;  inj_v <= 16'd0;  inj_addr <= 9'd0;
            err_sticky <= 1'b0;  unc_sticky <= 1'b0;
            last_err   <= 1'b0;  last_unc   <= 1'b0;  last_lvalid <= 1'b0;
            corr_cnt   <= 8'd0;  unc_cnt    <= 8'd0;
            last_p     <= {PW{1'b0}};
            last_raw   <= 32'd0; out_data   <= 32'd0;
        end else begin

            if (reg_wr && ph == PH_FIRST) begin
                case (dp_idx)
                    R_STATUS: begin
                        err_sticky <= 1'b0;  unc_sticky <= 1'b0;
                        corr_cnt   <= 8'd0;  unc_cnt    <= 8'd0;
                    end
                    R_CTRL:  begin scrub_en <= HWDATA[0]; err_resp_en <= HWDATA[1]; end
                    R_INJD:  inj_d <= HWDATA;
                    R_INJH:  inj_h <= HWDATA[19:0];
                    R_INJV:  inj_v <= HWDATA[15:0];
                    R_INJGO: inj_addr <= HWDATA[8:0];
                    default: ;
                endcase
            end

            if (in_dec) begin
                out_data    <= dec_dout;
                last_raw    <= rd_d;
                last_err    <= dec_err;
                last_unc    <= dec_unc;
                last_p      <= rd_p;
                last_lvalid <= dec_lvalid;
            end
            if (in_fix) begin
                if (last_err) err_sticky <= 1'b1;
                if (last_unc) unc_sticky <= 1'b1;
                if (last_err & ~last_unc & (corr_cnt != 8'hFF)) corr_cnt <= corr_cnt + 8'd1;
                if (last_unc & (unc_cnt != 8'hFF))              unc_cnt  <= unc_cnt  + 8'd1;
            end
        end
    end

    wire [67:0] rep_loc;
    generate
        if (REPORT_EN && ECC_TYPE == 0) begin : g_rep_dmc
            wire [19:0] chk_h;
            wire [15:0] chk_v;
            dmc_encoder u_enc_rep (
                .d_wr (out_data), .d_rd (32'd0), .en (1'b0), .h_out (chk_h), .v_out (chk_v)
            );
            assign rep_loc = {chk_v ^ last_p[15:0], chk_h ^ last_p[35:16], last_raw ^ out_data};
        end else if (REPORT_EN && ECC_TYPE == 1) begin : g_rep_ham
            wire [6:0] chk_p;
            hamming_enc u_enc_rep (
                .d_wr (out_data), .d_rd (32'd0), .en (1'b0), .p_out (chk_p)
            );
            assign rep_loc = last_unc ? 68'd0 : {29'd0, chk_p ^ last_p, last_raw ^ out_data};
        end else begin : g_rep_none
            assign rep_loc = 68'd0;
        end
    endgenerate

    wire [2:0] pc4 [0:16];
    genvar gi;
    generate
        for (gi = 0; gi < 17; gi = gi + 1) begin : g_pc4
            assign pc4[gi] = {2'd0, rep_loc[4*gi]} + {2'd0, rep_loc[4*gi+1]} +
                             {2'd0, rep_loc[4*gi+2]} + {2'd0, rep_loc[4*gi+3]};
        end
    endgenerate
    wire [3:0] pc8_0 = pc4[0]  + pc4[1],  pc8_1 = pc4[2]  + pc4[3],  pc8_2 = pc4[4]  + pc4[5],
               pc8_3 = pc4[6]  + pc4[7],  pc8_4 = pc4[8]  + pc4[9],  pc8_5 = pc4[10] + pc4[11],
               pc8_6 = pc4[12] + pc4[13], pc8_7 = pc4[14] + pc4[15];
    wire [4:0] pc16_0 = pc8_0 + pc8_1, pc16_1 = pc8_2 + pc8_3, pc16_2 = pc8_4 + pc8_5, pc16_3 = pc8_6 + pc8_7;
    wire [5:0] pc32_0 = pc16_0 + pc16_1, pc32_1 = pc16_2 + pc16_3;
    wire [6:0] rep_cnt = ({1'b0, pc32_0} + {1'b0, pc32_1}) + {4'd0, pc4[16]};

    reg [6:0] rep_first;
    integer fi;
    always @* begin
        rep_first = 7'd127;
        for (fi = 67; fi >= 0; fi = fi - 1)
            if (rep_loc[fi]) rep_first = fi;
    end

    always @* begin
        HRDATA = 32'd0;
        if (ram_rd) begin

            HRDATA = (ph == PH_DEC) ? rd_d : out_data;
        end else if (reg_rd) begin
            case (dp_idx)
                R_STATUS: HRDATA = {8'd0, unc_cnt, corr_cnt, 3'd0, last_lvalid,
                                    last_unc, last_err, unc_sticky, err_sticky};
                R_CTRL:   HRDATA = {30'd0, err_resp_en, scrub_en};
                R_LOC0:   HRDATA = rep_loc[31:0];
                R_LOC1:   HRDATA = rep_loc[63:32];
                R_LOC2:   HRDATA = {9'd0, rep_first, 1'b0, rep_cnt, 4'd0, rep_loc[67:64]};
                R_RAW:    HRDATA = last_raw;
                R_INJD:   HRDATA = inj_d;
                R_INJH:   HRDATA = {12'd0, inj_h};
                R_INJV:   HRDATA = {16'd0, inj_v};
                default:  HRDATA = 32'd0;
            endcase
        end
    end

    assign dbg_error  = last_err;
    assign dbg_uncorr = last_unc;

endmodule

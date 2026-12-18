`timescale 1ns/1ps

module uart_report #(
    parameter ECC_TYPE     = 0,
    parameter LOCATOR_MODE = 1,
    parameter TRIALS       = 1000,
    parameter L_MAX        = 8
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,
    input  wire [2:0]  line_id,
    output wire        busy,

    input  wire [31:0] w_data,
    input  wire [31:0] raw_data,
    input  wire [31:0] out_data,
    input  wire [67:0] inj68,
    input  wire [67:0] loc68,
    input  wire        st_err,
    input  wire        st_unc,
    input  wire        bus_err,
    input  wire [6:0]  loc_cnt,
    input  wire [6:0]  loc_first,
    input  wire [1:0]  cls,
    input  wire [4:0]  len,
    input  wire [15:0] bcd_fix,
    input  wire [15:0] bcd_det,
    input  wire [15:0] bcd_sdc,

    output wire        tx
);

    function [7:0] hexc;
        input [3:0] n;
        begin
            hexc = (n < 4'd10) ? (8'h30 + {4'd0, n}) : (8'h37 + {4'd0, n});
        end
    endfunction

    function [3:0] nib32;
        input [31:0] x;
        input [5:0]  k;
        reg   [31:0] t;
        begin
            t     = x >> (28 - 4 * k);
            nib32 = t[3:0];
        end
    endfunction

    function [3:0] nib68;
        input [67:0] x;
        input [5:0]  k;
        reg   [67:0] t;
        begin
            t     = x >> (64 - 4 * k);
            nib68 = t[3:0];
        end
    endfunction

    function [11:0] dec3;
        input [6:0] v;
        reg   [6:0] r;
        reg   [6:0] t, u;
        begin
            r    = (v >= 7'd100) ? v - 7'd100 : v;
            t    = r / 7'd10;
            u    = r - t * 7'd10;
            dec3 = {((v >= 7'd100) ? 4'd1 : 4'd0), t[3:0], u[3:0]};
        end
    endfunction

    localparam [7:0] CR = 8'h0D, LF = 8'h0A, SP = 8'h20, COL = 8'h3A;
    localparam [7:0] MCH = (ECC_TYPE == 1) ? "H" : (ECC_TYPE == 2) ? "N" :
                           (8'h30 + LOCATOR_MODE);

    localparam [3:0] T3 = (TRIALS / 1000) % 10, T2 = (TRIALS / 100) % 10,
                     T1 = (TRIALS / 10) % 10,   T0 = TRIALS % 10;

    reg [2:0] line;
    reg [5:0] idx;
    reg [1:0] st;
    reg [7:0] tx_data;
    reg       tx_start;
    wire      tx_busy;

    assign busy = (st != 2'd0);

    localparam [5:0] LO = (L_MAX > 9) ? 6'd1 : 6'd0;
    wire [4:0] lmod = (len >= 5'd10) ? len - 5'd10 : len;
    wire [5:0] jdx  = (LO != 6'd0 && idx > 6'd3) ? idx - 6'd1 : idx;

    reg [5:0] llen;
    always @* begin
        case (line)
            3'd0: llen = 6'd34;
            3'd1: llen = 6'd41;
            3'd2: llen = 6'd36;
            3'd3: llen = 6'd16;
            3'd4: llen = 6'd19;
            default: llen = 6'd26 + LO;
        endcase
    end

    wire [11:0] dcnt = dec3(loc_cnt);
    wire [11:0] dfst = dec3(loc_first);
    reg  [7:0]  ch;

    always @* begin
        ch = SP;
        if (idx == llen - 6'd2)      ch = CR;
        else if (idx == llen - 6'd1) ch = LF;
        else case (line)

            3'd0: begin
                if      (idx == 0)  ch = "W";
                else if (idx == 1)  ch = COL;
                else if (idx <= 9)  ch = hexc(nib32(w_data,   idx - 6'd2));
                else if (idx == 11) ch = "R";
                else if (idx == 12) ch = COL;
                else if (idx >= 13 && idx <= 20) ch = hexc(nib32(raw_data, idx - 6'd13));
                else if (idx == 22) ch = "O";
                else if (idx == 23) ch = COL;
                else if (idx >= 24 && idx <= 31) ch = hexc(nib32(out_data, idx - 6'd24));
            end

            3'd1: begin
                if      (idx == 0)  ch = "I";
                else if (idx == 1)  ch = COL;
                else if (idx <= 18) ch = hexc(nib68(inj68, idx - 6'd2));
                else if (idx == 20) ch = "L";
                else if (idx == 21) ch = COL;
                else if (idx >= 22 && idx <= 38) ch = hexc(nib68(loc68, idx - 6'd22));
            end

            3'd2: begin
                case (idx)
                    6'd0:  ch = "E";   6'd1:  ch = COL;  6'd2:  ch = st_err  ? "1" : "0";
                    6'd4:  ch = "U";   6'd5:  ch = COL;  6'd6:  ch = st_unc  ? "1" : "0";
                    6'd8:  ch = "B";   6'd9:  ch = COL;  6'd10: ch = bus_err ? "1" : "0";
                    6'd12: ch = "M";   6'd13: ch = COL;  6'd14: ch = MCH;
                    6'd16: ch = "N";   6'd17: ch = COL;
                    6'd18: ch = hexc(dcnt[11:8]); 6'd19: ch = hexc(dcnt[7:4]); 6'd20: ch = hexc(dcnt[3:0]);
                    6'd22: ch = "F";   6'd23: ch = COL;
                    6'd24: ch = hexc(dfst[11:8]); 6'd25: ch = hexc(dfst[7:4]); 6'd26: ch = hexc(dfst[3:0]);
                    6'd28: ch = "-";   6'd29: ch = ">";
                    6'd31: ch = (cls == 2'd0) ? "F" : (cls == 2'd1) ? "D" : "S";
                    6'd32: ch = (cls == 2'd0) ? "I" : (cls == 2'd1) ? "E" : "D";
                    6'd33: ch = (cls == 2'd0) ? "X" : (cls == 2'd1) ? "T" : "C";
                    default: ch = SP;
                endcase
            end
            3'd3: ch = "-";

            3'd4: begin
                case (idx)
                    6'd0: ch = "A"; 6'd1: ch = "U"; 6'd2: ch = "T"; 6'd3: ch = "O";
                    6'd5: ch = "M"; 6'd6: ch = COL; 6'd7: ch = MCH;
                    6'd9: ch = "N"; 6'd10: ch = "/"; 6'd11: ch = "L"; 6'd12: ch = "=";
                    6'd13: ch = hexc(T3); 6'd14: ch = hexc(T2);
                    6'd15: ch = hexc(T1); 6'd16: ch = hexc(T0);
                    default: ch = SP;
                endcase
            end

            default: begin
                if (LO != 6'd0 && idx == 6'd2)      ch = (len >= 5'd10) ? "1" : "0";
                else if (LO != 6'd0 && idx == 6'd3) ch = hexc(lmod[3:0]);
                else case (jdx)
                    6'd0:  ch = "L"; 6'd1: ch = COL; 6'd2: ch = hexc(len[3:0]);
                    6'd4:  ch = "F"; 6'd5: ch = COL;
                    6'd6:  ch = hexc(bcd_fix[15:12]); 6'd7:  ch = hexc(bcd_fix[11:8]);
                    6'd8:  ch = hexc(bcd_fix[7:4]);   6'd9:  ch = hexc(bcd_fix[3:0]);
                    6'd11: ch = "D"; 6'd12: ch = COL;
                    6'd13: ch = hexc(bcd_det[15:12]); 6'd14: ch = hexc(bcd_det[11:8]);
                    6'd15: ch = hexc(bcd_det[7:4]);   6'd16: ch = hexc(bcd_det[3:0]);
                    6'd18: ch = "S"; 6'd19: ch = COL;
                    6'd20: ch = hexc(bcd_sdc[15:12]); 6'd21: ch = hexc(bcd_sdc[11:8]);
                    6'd22: ch = hexc(bcd_sdc[7:4]);   6'd23: ch = hexc(bcd_sdc[3:0]);
                    default: ch = SP;
                endcase
            end
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st <= 2'd0;  line <= 3'd0;  idx <= 6'd0;
            tx_data <= 8'h20;  tx_start <= 1'b0;
        end else begin
            tx_start <= 1'b0;
            case (st)
                2'd0: if (start) begin
                    line <= line_id;
                    idx  <= 6'd0;
                    st   <= 2'd1;
                end
                2'd1: if (!tx_busy) begin
                    tx_data  <= ch;
                    tx_start <= 1'b1;
                    st       <= 2'd2;
                end
                2'd2: st <= 2'd3;
                2'd3: if (!tx_busy) begin
                    if (idx == llen - 6'd1) st <= 2'd0;
                    else begin idx <= idx + 6'd1; st <= 2'd1; end
                end
            endcase
        end
    end

    uart_tx u_tx (
        .clk      (clk),
        .rst_n    (rst_n),
        .tx_data  (tx_data),
        .tx_start (tx_start),
        .tx_busy  (tx_busy),
        .tx       (tx)
    );

endmodule

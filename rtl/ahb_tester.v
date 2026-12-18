`timescale 1ns/1ps

module ahb_tester #(
    parameter TRIALS       = 1000,
    parameter L_MAX        = 8,
    parameter CW_BITS      = 68,
    parameter ECC_TYPE     = 0,
    parameter LOCATOR_MODE = 1
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start_manual,
    input  wire        start_auto,

    output reg  [31:0] HADDR,
    output reg         HWRITE,
    output reg  [1:0]  HTRANS,
    output reg  [2:0]  HSIZE,
    output reg  [31:0] HWDATA,
    input  wire [31:0] HRDATA,
    input  wire        HREADY,
    input  wire        HRESP,

    output wire        uart_tx,
    output wire [5:0]  led
);

    reg [31:0] r1, r2;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            r1 <= 32'h2545F491;
            r2 <= 32'h9E3779B9;
        end else begin
            r1 <= xs32(r1);
            r2 <= xs32(r2);
        end
    end

    function [31:0] xs32;
        input [31:0] x;
        reg   [31:0] t;
        begin
            t    = x ^ (x << 13);
            t    = t ^ (t >> 17);
            xs32 = t ^ (t << 5);
        end
    endfunction

    localparam [1:0] HT_IDLE = 2'b00, HT_NONSEQ = 2'b10;

    reg        op_req;
    reg        op_wr;
    reg [31:0] op_addr, op_wdata;
    reg [31:0] op_rdata;
    reg        op_err, op_done;
    reg [1:0]  bstate;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            HADDR <= 32'd0;  HWRITE <= 1'b0;  HTRANS <= HT_IDLE;
            HSIZE <= 3'b010; HWDATA <= 32'd0;
            bstate <= 2'd0;  op_done <= 1'b0;
            op_rdata <= 32'd0; op_err <= 1'b0;
        end else begin
            op_done <= 1'b0;
            case (bstate)
                2'd0: if (op_req) begin
                    HADDR  <= op_addr;
                    HWRITE <= op_wr;
                    HTRANS <= HT_NONSEQ;
                    HSIZE  <= 3'b010;
                    bstate <= 2'd1;
                end
                2'd1: if (HREADY) begin
                    HTRANS <= HT_IDLE;
                    HWDATA <= op_wdata;
                    bstate <= 2'd2;
                end
                2'd2: if (HREADY) begin
                    op_rdata <= HRDATA;
                    op_err   <= HRESP;
                    op_done  <= 1'b1;
                    bstate   <= 2'd0;
                end
                default: bstate <= 2'd0;
            endcase
        end
    end

    reg  [4:0]  cur_len;
    localparam [6:0] CW1 = CW_BITS + 1;
    wire [6:0]  span  = CW1 - {2'd0, cur_len};
    wire [22:0] prod  = r2[15:0] * span;
    wire [6:0]  pos   = prod[22:16];
    wire [15:0] ones  = 16'hFFFF >> (5'd16 - cur_len);
    wire [67:0] mask_new = {52'd0, ones} << pos;

    function [15:0] bcd_inc;
        input [15:0] x;
        begin
            bcd_inc = x;
            if (x != 16'h9999) begin
                if (x[3:0] != 4'd9)        bcd_inc[3:0] = x[3:0] + 4'd1;
                else begin
                    bcd_inc[3:0] = 4'd0;
                    if (x[7:4] != 4'd9)    bcd_inc[7:4] = x[7:4] + 4'd1;
                    else begin
                        bcd_inc[7:4] = 4'd0;
                        if (x[11:8] != 4'd9) bcd_inc[11:8] = x[11:8] + 4'd1;
                        else begin
                            bcd_inc[11:8]  = 4'd0;
                            bcd_inc[15:12] = x[15:12] + 4'd1;
                        end
                    end
                end
            end
        end
    endfunction

    reg        p_start;
    reg [2:0]  p_line;
    wire       p_busy;

    reg [31:0] t_data, t_rdata, t_status, t_loc0, t_loc1, t_loc2, t_raw;
    reg        t_resp;
    reg [67:0] t_mask;
    reg [8:0]  t_addr;
    reg [1:0]  t_cls;
    reg [15:0] c_fix, c_det, c_sdc, c_trial;

    uart_report #(.ECC_TYPE(ECC_TYPE), .LOCATOR_MODE(LOCATOR_MODE), .TRIALS(TRIALS), .L_MAX(L_MAX)) u_rep (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (p_start),
        .line_id  (p_line),
        .busy     (p_busy),
        .w_data   (t_data),
        .raw_data (t_raw),
        .out_data (t_rdata),
        .inj68    (t_mask),
        .loc68    ({t_loc2[3:0], t_loc1, t_loc0}),
        .st_err   (t_status[2]),
        .st_unc   (t_status[3]),
        .bus_err  (t_resp),
        .loc_cnt  (t_loc2[14:8]),
        .loc_first(t_loc2[22:16]),
        .cls      (t_cls),
        .len      (cur_len),
        .bcd_fix  (c_fix),
        .bcd_det  (c_det),
        .bcd_sdc  (c_sdc),
        .tx       (uart_tx)
    );

    localparam [3:0] T_IDLE  = 4'd0,  T_NEW   = 4'd1,  T_OP    = 4'd2,
                     T_WAIT  = 4'd3,  T_CLASS = 4'd4,  T_PRINT = 4'd5,
                     T_PWAIT = 4'd6,  T_NEXT  = 4'd7,  T_DONE  = 4'd8;

    reg [3:0]  st, st_after;
    reg [3:0]  step;
    reg        mode_auto;
    reg [2:0]  pline_q;
    reg        sdc_seen;
    reg [2:0]  res_led;

    localparam [31:0] A_STATUS = 32'h1000, A_LOC0 = 32'h1008, A_LOC1 = 32'h100C,
                      A_LOC2   = 32'h1010, A_RAW  = 32'h1014, A_INJD = 32'h1018,
                      A_INJH   = 32'h101C, A_INJV = 32'h1020, A_INJGO = 32'h1024;

    localparam [15:0] TRIALS16 = TRIALS;
    wire [3:0] last_step = mode_auto ? 4'd5 : 4'd10;

    always @* begin
        op_wr = 1'b0;  op_addr = 32'd0;  op_wdata = 32'd0;
        case (step)
            4'd0:  begin op_wr = 1'b1; op_addr = {21'd0, t_addr, 2'b00}; op_wdata = t_data; end
            4'd1:  begin op_wr = 1'b1; op_addr = A_INJD;  op_wdata = t_mask[31:0]; end
            4'd2:  begin op_wr = 1'b1; op_addr = A_INJH;  op_wdata = {12'd0, t_mask[51:32]}; end
            4'd3:  begin op_wr = 1'b1; op_addr = A_INJV;  op_wdata = {16'd0, t_mask[67:52]}; end
            4'd4:  begin op_wr = 1'b1; op_addr = A_INJGO; op_wdata = {23'd0, t_addr}; end
            4'd5:  begin op_addr = {21'd0, t_addr, 2'b00}; end
            4'd6:  op_addr = A_STATUS;
            4'd7:  op_addr = A_LOC0;
            4'd8:  op_addr = A_LOC1;
            4'd9:  op_addr = A_LOC2;
            default: op_addr = A_RAW;
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st <= T_IDLE;  st_after <= T_IDLE;  step <= 4'd0;  mode_auto <= 1'b0;
            op_req <= 1'b0;  p_start <= 1'b0;  p_line <= 3'd0;  pline_q <= 3'd0;
            cur_len <= 5'd1;
            t_data <= 32'd0; t_rdata <= 32'd0; t_status <= 32'd0; t_loc0 <= 32'd0;
            t_loc1 <= 32'd0; t_loc2 <= 32'd0;  t_raw <= 32'd0;    t_resp <= 1'b0;
            t_mask <= 68'd0; t_addr <= 9'd0;   t_cls <= 2'd0;
            c_fix <= 16'd0;  c_det <= 16'd0;   c_sdc <= 16'd0;    c_trial <= 16'd0;
            sdc_seen <= 1'b0; res_led <= 3'd0;
        end else begin
            op_req  <= 1'b0;
            p_start <= 1'b0;
            case (st)
                T_IDLE: begin
                    if (start_manual) begin
                        mode_auto <= 1'b0;
                        cur_len   <= (L_MAX > 8) ? {1'b0, r1[3:0]} + 5'd1
                                                 : {2'b0, r1[2:0]} + 5'd1;
                        st        <= T_NEW;
                    end else if (start_auto) begin
                        mode_auto <= 1'b1;
                        cur_len   <= 5'd1;
                        c_fix <= 16'd0; c_det <= 16'd0; c_sdc <= 16'd0; c_trial <= 16'd0;
                        sdc_seen  <= 1'b0;
                        p_line    <= 3'd4;  st_after <= T_NEW;
                        st        <= T_PRINT;
                    end
                end

                T_NEW: begin
                    t_data <= r1;
                    t_addr <= r2[24:16];
                    t_mask <= mask_new;
                    step   <= 4'd0;
                    st     <= T_OP;
                end

                T_OP: begin
                    op_req <= 1'b1;
                    st     <= T_WAIT;
                end

                T_WAIT: if (op_done) begin
                    case (step)
                        4'd5:  begin t_rdata <= op_rdata; t_resp <= op_err; end
                        4'd6:  t_status <= op_rdata;
                        4'd7:  t_loc0   <= op_rdata;
                        4'd8:  t_loc1   <= op_rdata;
                        4'd9:  t_loc2   <= op_rdata;
                        4'd10: t_raw    <= op_rdata;
                        default: ;
                    endcase
                    if (step == last_step) st <= T_CLASS;
                    else begin step <= step + 4'd1; st <= T_OP; end
                end

                T_CLASS: begin
                    if (t_resp)                  begin t_cls <= 2'd1; res_led <= 3'b010; end
                    else if (t_rdata == t_data)  begin t_cls <= 2'd0; res_led <= 3'b001; end
                    else                         begin t_cls <= 2'd2; res_led <= 3'b100; end

                    if (mode_auto) begin
                        if (t_resp)                 c_det <= bcd_inc(c_det);
                        else if (t_rdata == t_data) c_fix <= bcd_inc(c_fix);
                        else begin                  c_sdc <= bcd_inc(c_sdc); sdc_seen <= 1'b1; end
                        c_trial <= c_trial + 16'd1;
                        st      <= T_NEXT;
                    end else begin
                        p_line <= 3'd0;  st_after <= T_NEXT;
                        st     <= T_PRINT;
                    end
                end

                T_PRINT: begin
                    if (!p_busy) begin
                        p_start <= 1'b1;
                        pline_q <= p_line;
                        st      <= T_PWAIT;
                    end
                end

                T_PWAIT: begin

                    if (!p_start && !p_busy) begin
                        if (!mode_auto && pline_q < 3'd3) begin
                            p_line <= pline_q + 3'd1;
                            st     <= T_PRINT;
                        end else begin
                            st <= st_after;
                        end
                    end
                end

                T_NEXT: begin
                    if (!mode_auto) begin
                        st <= T_IDLE;
                    end else if (c_trial != TRIALS16) begin
                        st <= T_NEW;
                    end else begin
                        p_line   <= 3'd5;
                        st_after <= T_DONE;
                        st       <= T_PRINT;
                    end
                end

                T_DONE: begin
                    if (cur_len == L_MAX) begin
                        p_line   <= 3'd3;  st_after <= T_IDLE;
                        st       <= T_PRINT;
                        mode_auto <= 1'b0;
                    end else begin
                        cur_len <= cur_len + 5'd1;
                        c_fix <= 16'd0; c_det <= 16'd0; c_sdc <= 16'd0; c_trial <= 16'd0;
                        st      <= T_NEW;
                    end
                end

                default: st <= T_IDLE;
            endcase
        end
    end

    assign led = { sdc_seen,
                   res_led[2],
                   res_led[1],
                   res_led[0],
                   mode_auto,
                   (st != T_IDLE) };

endmodule

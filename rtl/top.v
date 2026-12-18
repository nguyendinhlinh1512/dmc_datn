`timescale 1ns/1ps

module top #(
    parameter ECC_TYPE     = 0,
    parameter LOCATOR_MODE = 1,
    parameter REPORT_EN    = 0,
    parameter TRIALS       = 1000,
    parameter L_MAX        = 16,
    parameter DEB_CYCLES   = 540_000
) (
    input  wire       clk_27m,
    input  wire       btn_s1,
    input  wire       btn_s2,
    output wire       uart_tx,
    output wire [5:0] led
);

    wire clk = clk_27m;

    reg [4:0] por = 5'd0;
    always @(posedge clk)
        if (!por[4]) por <= por + 5'd1;
    wire rst_n = por[4];

    wire s1_pulse, s2_pulse;
    btn_debounce #(.N(DEB_CYCLES)) u_db1 (.clk(clk), .rst_n(rst_n), .btn_n(btn_s1), .press(s1_pulse));
    btn_debounce #(.N(DEB_CYCLES)) u_db2 (.clk(clk), .rst_n(rst_n), .btn_n(btn_s2), .press(s2_pulse));

    wire [31:0] haddr, hwdata, hrdata;
    wire        hwrite, hreadyout, hresp;
    wire [1:0]  htrans;
    wire [2:0]  hsize;
    wire        hready = hreadyout;
    wire        dbg_error, dbg_uncorr;
    wire [5:0]  t_led;

    localparam CW_BITS = (ECC_TYPE == 0) ? 68 : (ECC_TYPE == 1) ? 39 : 32;

    ahb_tester #(
        .TRIALS       (TRIALS),
        .L_MAX        (L_MAX),
        .CW_BITS      (CW_BITS),
        .ECC_TYPE     (ECC_TYPE),
        .LOCATOR_MODE (LOCATOR_MODE)
    ) u_tester (
        .clk          (clk),
        .rst_n        (rst_n),
        .start_manual (s1_pulse),
        .start_auto   (s2_pulse),
        .HADDR        (haddr),
        .HWRITE       (hwrite),
        .HTRANS       (htrans),
        .HSIZE        (hsize),
        .HWDATA       (hwdata),
        .HRDATA       (hrdata),
        .HREADY       (hready),
        .HRESP        (hresp),
        .uart_tx      (uart_tx),
        .led          (t_led)
    );

    dmc_mem_ctrl #(
        .ECC_TYPE     (ECC_TYPE),
        .LOCATOR_MODE (LOCATOR_MODE),
        .REPORT_EN    (REPORT_EN)
    ) u_mem (
        .HCLK       (clk),
        .HRESETn    (rst_n),
        .HSEL       (1'b1),
        .HADDR      (haddr),
        .HWRITE     (hwrite),
        .HTRANS     (htrans),
        .HSIZE      (hsize),
        .HWDATA     (hwdata),
        .HREADY     (hready),
        .HRDATA     (hrdata),
        .HREADYOUT  (hreadyout),
        .HRESP      (hresp),
        .dbg_error  (dbg_error),
        .dbg_uncorr (dbg_uncorr)
    );

    assign led = ~t_led;

endmodule

module btn_debounce #(
    parameter N = 540_000
) (
    input  wire clk,
    input  wire rst_n,
    input  wire btn_n,
    output reg  press
);
    reg        s0, s1, stable;
    reg [19:0] cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s0 <= 1'b1;  s1 <= 1'b1;  stable <= 1'b1;  cnt <= 20'd0;  press <= 1'b0;
        end else begin
            s0    <= btn_n;
            s1    <= s0;
            press <= 1'b0;
            if (s1 == stable) begin
                cnt <= 20'd0;
            end else if (cnt == N - 1) begin
                cnt    <= 20'd0;
                stable <= s1;
                press  <= stable & ~s1;
            end else begin
                cnt <= cnt + 20'd1;
            end
        end
    end
endmodule

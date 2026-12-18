`timescale 1ns/1ps

module uart_tx (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [7:0]  tx_data,
    input  wire        tx_start,
    output wire        tx_busy,
    output wire        tx
);

    localparam DIVIDER = 234;
    localparam CNT_W = 9;

    reg [CNT_W-1:0] baud_cnt;
    reg             baud_tick;
    reg [CNT_W-1:0] baud_div;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            baud_cnt <= 0;
            baud_tick <= 1'b0;
        end else begin
            baud_tick <= 1'b0;
            if (baud_cnt == DIVIDER - 1) begin
                baud_cnt <= 0;
                baud_tick <= 1'b1;
            end else
                baud_cnt <= baud_cnt + 1'b1;
        end
    end

    localparam IDLE  = 2'd0;
    localparam START = 2'd1;
    localparam DATA  = 2'd2;
    localparam STOP  = 2'd3;

    reg [3:0] bit_cnt;
    reg [1:0] state;
    reg [7:0] shift_reg;
    reg       tx_reg;

    assign tx = tx_reg;
    assign tx_busy = (state != IDLE);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            bit_cnt <= 0;
            tx_reg <= 1'b1;
        end else begin
            case (state)
                IDLE: begin
                    tx_reg <= 1'b1;
                    if (tx_start && !tx_busy) begin
                        shift_reg <= tx_data;
                        state <= START;
                    end
                end

                START: begin
                    if (baud_tick) begin
                        tx_reg <= 1'b0;
                        state <= DATA;
                        bit_cnt <= 0;
                    end
                end

                DATA: begin
                    if (baud_tick) begin
                        tx_reg <= shift_reg[0];
                        shift_reg <= {1'b0, shift_reg[7:1]};
                        bit_cnt <= bit_cnt + 1'b1;
                        if (bit_cnt == 7)
                            state <= STOP;
                    end
                end

                STOP: begin
                    if (baud_tick) begin
                        tx_reg <= 1'b1;
                        state <= IDLE;
                    end
                end
            endcase
        end
    end

endmodule

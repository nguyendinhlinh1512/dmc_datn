`timescale 1ns/1ps

module tb_uart_tx;

    localparam BIT = 234;

    reg        clk, rst_n;
    reg  [7:0] tx_data;
    reg        tx_start;
    wire       tx_busy, tx;

    uart_tx dut (
        .clk      (clk),
        .rst_n    (rst_n),
        .tx_data  (tx_data),
        .tx_start (tx_start),
        .tx_busy  (tx_busy),
        .tx       (tx)
    );

    initial clk = 1'b0;
    always #18.5 clk = ~clk;

    integer errors, i, k, t0, t1;
    reg [7:0] rx_byte, tv;
    reg       stop_ok;

    task send;
        input [7:0] b;
        begin
            while (tx_busy) @(posedge clk);
            @(negedge clk);
            tx_data  = b;
            tx_start = 1'b1;
            @(negedge clk);
            tx_start = 1'b0;
        end
    endtask

    task recv;
        begin
            @(negedge tx);
            t0 = $time;
            repeat (BIT + BIT / 2) @(posedge clk);
            for (k = 0; k < 8; k = k + 1) begin
                rx_byte[k] = tx;
                repeat (BIT) @(posedge clk);
            end
            stop_ok = tx;
        end
    endtask

    initial begin
`ifdef DUMP
        $dumpfile("tb_uart_tx.vcd");
        $dumpvars(0, tb_uart_tx);
`endif
        errors = 0;
        rst_n = 1'b0;  tx_data = 8'h00;  tx_start = 1'b0;
        repeat (5) @(posedge clk);
        rst_n = 1'b1;
        repeat (5) @(posedge clk);

        if (tx !== 1'b1 || tx_busy !== 1'b0) begin
            errors = errors + 1;
            $display("LOI: sau reset tx = %b, tx_busy = %b (mong 1, 0)", tx, tx_busy);
        end

        for (i = 0; i < 8; i = i + 1) begin
            case (i)
                0: tv = 8'h55;
                1: tv = 8'hAA;
                2: tv = 8'h00;
                3: tv = 8'hFF;
                4: tv = 8'h41;
                5: tv = 8'h0D;
                6: tv = 8'h80;
                default: tv = 8'h01;
            endcase
            fork
                send(tv);
                recv;
            join
            if (rx_byte !== tv || stop_ok !== 1'b1) begin
                errors = errors + 1;
                $display("LOI: gui %h, thu %h, bit stop = %b", tv, rx_byte, stop_ok);
            end else
                $display("gui %h -> thu %h, bit stop = %b", tv, rx_byte, stop_ok);
        end

        fork
            send(8'h55);
            begin
                @(negedge tx);  t0 = $time;
                @(posedge tx);  t1 = $time;
            end
        join
        $display("do rong bit start = %0d ns (mong %0d ns = 234 chu ky)", t1 - t0, BIT * 37);
        if (t1 - t0 != BIT * 37) errors = errors + 1;

        while (tx_busy) @(posedge clk);
        repeat (2 * BIT) @(posedge clk);
        if (tx !== 1'b1) errors = errors + 1;

        if (errors == 0) $display("tb_uart_tx: PASS");
        else             $display("tb_uart_tx: FAIL: %0d loi", errors);
        $finish;
    end

endmodule
